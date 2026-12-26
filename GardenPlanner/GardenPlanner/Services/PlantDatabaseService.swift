import Foundation

/// Loads and manages the in-app plant database.
/// Data is shipped as a versioned JSON file — works offline, no server.
///
/// Sources: USDA plants database, extension recommendations, seed catalogs.
/// ~150 plants / 600+ varieties from the start.

@MainActor
final class PlantDatabaseService {
    static let shared = PlantDatabaseService()

    private init() {}
    /// Bumped with the bundled dataset (plants.json `version`) so Settings →
    /// About and the file agree. 2.2.0 = planting seasons; fall plantings
    /// (garlic, spring bulbs) anchor to the first frost. 2.1.0 = timing
    /// offsets made explicit, real plant geometry, +38 varieties.
    static let version = "2.2.0"

    /// Session cache — the bundled database is static, so decoding once and
    /// reusing keeps search and list views fast.
    var cachedVarieties: [Variety]? { _cachedVarieties }
    private var _cachedVarieties: [Variety]?

    /// True when the bundled plants.json is missing or undecodable and the
    /// service fell back to the 8 demo varieties (audit §5.2 — mirror the
    /// `cloudKitSyncDegraded` pattern so the degradation is user-visible
    /// instead of silent). Read by Settings → About.
    static var isDegraded = false

    /// Load all varieties from the bundled JSON file (cached after first load).
    func loadVarieties() async -> [Variety] {
        if _cachedVarieties == nil { _cachedVarieties = loadCachedVarieties() }
        return _cachedVarieties ?? []
    }

    /// Synchronous fallback for legacy callers. Prefer the async version.
    func loadVarietiesSync() -> [Variety] {
        if _cachedVarieties == nil { _cachedVarieties = loadCachedVarieties() }
        return _cachedVarieties ?? []
    }

    /// Reload the bundled database, clearing the session cache first.
    /// Used by the degraded banner's explicit recovery action.
    func reloadVarieties() -> [Variety] {
        _cachedVarieties = nil
        return loadVarietiesSync()
    }

    /// Decode the bundled plants.json once, falling back to demo data on failure.
    ///
    /// Decoding is per-variety, not per-file: one malformed row used to fail
    /// the whole `Decodable`, which silently replaced all 159 varieties with
    /// the 8-variety demo set. A single bad `"antagonists": "Potatoes"` (a
    /// string where the model wants an array) cost the entire database, and
    /// every feature keyed off it — search, companions, planning, the
    /// preservation catalog — went dark with nothing but an NSLog to show for
    /// it. Now a bad row is skipped and named, and the rest still load.
    private func loadCachedVarieties() -> [Variety] {
        guard let url = Bundle.main.url(forResource: "plants", withExtension: "json") else {
            // Release-visible (audit §5.2): a DEBUG-only print hid this exact
            // failure mode the last time it broke the 121-variety database.
            NSLog("GardenPlanner: plants.json not found in bundle — using demo data")
            Self.isDegraded = true
            _cachedVarieties = demoVarieties
            return demoVarieties
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        // The file's own shape first: `varieties` is the only part that needs
        // decoding, and reading it as raw JSON is what lets a single row fail
        // on its own.
        guard let root = try? JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any],
              let rows = root["varieties"] as? [[String: Any]]
        else {
            NSLog("GardenPlanner: plants.json has no \"varieties\" array — using demo data")
            Self.isDegraded = true
            _cachedVarieties = demoVarieties
            return demoVarieties
        }

        var varieties: [Variety] = []
        varieties.reserveCapacity(rows.count)
        var skipped: [String] = []

        for row in rows {
            guard let data = try? JSONSerialization.data(withJSONObject: row) else {
                skipped.append("<unserialisable row>")
                continue
            }
            do {
                try varieties.append(decoder.decode(Variety.self, from: data))
            } catch {
                // Name the crop and the reason, so the next bad row is a
                // one-line fix instead of a hunt.
                let name = (row["name"] as? String) ?? "<unnamed>"
                NSLog("GardenPlanner: skipping variety \"\(name)\": \(error.localizedDescription)")
                skipped.append(name)
            }
        }

        // Partial load is still a degraded load — say so rather than letting
        // 150-of-159 look like success.
        Self.isDegraded = varieties.isEmpty
        _skippedVarietyNames = skipped
        if !skipped.isEmpty {
            NSLog(
                "GardenPlanner: loaded \(varieties.count)/\(rows.count) varieties; skipped \(skipped.count): \(skipped.prefix(8).joined(separator: ", "))"
            )
        }

        guard !varieties.isEmpty else {
            Self.isDegraded = true
            _cachedVarieties = demoVarieties
            _skippedVarietyNames = skipped
            return demoVarieties
        }

        _cachedVarieties = varieties
        return varieties
    }

    /// Varieties that failed to decode on the last load, by name. Empty in a
    /// healthy build; `DatasetVersionAgreementTests` asserts it stays that way
    /// so a future bad row fails a test instead of quietly shrinking the
    /// database.
    var skippedVarietyNames: [String] { _skippedVarietyNames }
    private var _skippedVarietyNames: [String] = []

    /// Search varieties by name, family, or category. Results are ranked:
    /// exact name-prefix matches first, then name matches, then family /
    /// category — so "Tom" surfaces tomatoes before a family coincidence.
    func search(query: String) -> [Variety] {
        let query = query.lowercased().trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return loadVarietiesSync() }
        let all = loadVarietiesSync()
        func rank(_ v: Variety) -> Int {
            if v.name.lowercased().hasPrefix(query) { return 0 }
            if v.name.lowercased().contains(query) { return 1 }
            if v.family.lowercased().contains(query) { return 2 }
            if v.category.rawValue.lowercased().contains(query) { return 3 }
            return Int.max
        }
        return all
            .filter { rank($0) != Int.max }
            .sorted { rank($0) < rank($1) }
    }

    /// Get varieties by category.
    func varieties(by category: PlantCategory) -> [Variety] {
        loadVarietiesSync().filter { $0.category == category }
    }

    /// Get companion-compatible varieties for a given variety name
    /// (case-insensitive; callers pass user-typed names).
    func companionVarieties(named name: String) -> [Variety] {
        guard let target = loadVarietiesSync().first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })
        else {
            return []
        }
        let antagonists = Set(target.antagonists.map { $0.lowercased() })
        return loadVarietiesSync().filter {
            $0.name.caseInsensitiveCompare(name) != .orderedSame
                && !antagonists.contains($0.name.lowercased())
        }
    }

    /// Lookup a variety by its barcode (whitespace-tolerant — scanners
    /// sometimes append a newline).
    func lookupByBarcode(_ barcode: String) -> Variety? {
        let barcode = barcode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !barcode.isEmpty else { return nil }
        return loadVarietiesSync().first(where: { $0.barcode == barcode })
    }

    // MARK: - Demo data (used when JSON file is missing)

    private var demoVarieties: [Variety] {
        [
            Variety(
                name: "Tomato 'Celebrity'",
                family: "Solanaceae",
                category: .nightshade,
                spacing: 60,
                depth: 3,
                daysToMature: 75,
                sunReq: .fullSun,
                moistureReq: .moderate,
                frostTolerance: .tender,
                waterNeed: .high,
                sowOffset: 60,
                transplantOffset: 0,
                harvestWindow: 30,
                companions: ["Basil", "Marigold", "Carrot", "Onion"],
                antagonists: ["Fennel", "Cabbage", "Potato"],
                sfgPerSquare: 1,
                matureHeight: 180,
                matureWidth: 90
            ),
            Variety(
                name: "Lettuce 'Oakleaf'",
                family: "Asteraceae",
                category: .leafyGreen,
                spacing: 20,
                depth: 0.5,
                daysToMature: 45,
                sunReq: .partialShade,
                moistureReq: .moderate,
                frostTolerance: .lightFrost,
                waterNeed: .moderate,
                sowOffset: 30,
                transplantOffset: 0,
                harvestWindow: 21,
                companions: ["Carrot", "Radish", "Strawberry"],
                antagonists: ["Broccoli", "Cauliflower"],
                sfgPerSquare: 9,
                matureHeight: 25,
                matureWidth: 20
            ),
            Variety(
                name: "Basil 'Genovese'",
                family: "Lamiaceae",
                category: .herb,
                spacing: 30,
                depth: 0.5,
                daysToMature: 60,
                sunReq: .fullSun,
                moistureReq: .moderate,
                frostTolerance: .tender,
                waterNeed: .moderate,
                sowOffset: 45,
                transplantOffset: 0,
                harvestWindow: 60,
                companions: ["Tomato", "Pepper", "Oregano"],
                antagonists: ["Sage", "Rue"],
                sfgPerSquare: 4,
                matureHeight: 45,
                matureWidth: 30
            ),
            Variety(
                name: "Carrot 'Nantes'",
                family: "Apiaceae",
                category: .root,
                spacing: 5,
                depth: 1,
                daysToMature: 70,
                sunReq: .partialSun,
                moistureReq: .moderate,
                frostTolerance: .moderateFrost,
                waterNeed: .moderate,
                sowOffset: 45,
                transplantOffset: 0,
                harvestWindow: 30,
                companions: ["Lettuce", "Radish", "Pea", "Onion"],
                antagonists: ["Dill", "Potato"],
                sfgPerSquare: 16,
                matureHeight: 30,
                matureWidth: 5
            ),
            Variety(
                name: "Zucchini 'Black Beauty'",
                family: "Cucurbitaceae",
                category: .gourd,
                spacing: 120,
                depth: 2,
                daysToMature: 50,
                sunReq: .fullSun,
                moistureReq: .high,
                frostTolerance: .tender,
                waterNeed: .high,
                sowOffset: 30,
                transplantOffset: 0,
                harvestWindow: 14,
                companions: ["Corn", "Bean", "Squash", "Marigold"],
                antagonists: ["Potato", "Rue"],
                sfgPerSquare: 1,
                matureHeight: 60,
                matureWidth: 120
            ),
            Variety(
                name: "Cucumber 'Marketmore'",
                family: "Cucurbitaceae",
                category: .gourd,
                spacing: 45,
                depth: 2,
                daysToMature: 55,
                sunReq: .fullSun,
                moistureReq: .high,
                frostTolerance: .tender,
                waterNeed: .high,
                sowOffset: 30,
                transplantOffset: 0,
                harvestWindow: 21,
                companions: ["Bean", "Corn", "Pea", "Sunflower"],
                antagonists: ["Potato", "Sage"],
                sfgPerSquare: 4,
                matureHeight: 120,
                matureWidth: 45
            ),
            Variety(
                name: "Basil 'Thai'",
                family: "Lamiaceae",
                category: .herb,
                spacing: 30,
                depth: 0.5,
                daysToMature: 60,
                sunReq: .fullSun,
                moistureReq: .moderate,
                frostTolerance: .tender,
                waterNeed: .moderate,
                sowOffset: 45,
                transplantOffset: 0,
                harvestWindow: 45,
                companions: ["Tomato", "Pepper", "Basil"],
                antagonists: ["Sage", "Rue"],
                sfgPerSquare: 4,
                matureHeight: 40,
                matureWidth: 30
            ),
            Variety(
                name: "Pea 'Sugar Snap'",
                family: "Fabaceae",
                category: .legume,
                spacing: 5,
                depth: 2,
                daysToMature: 60,
                sunReq: .partialSun,
                moistureReq: .moderate,
                frostTolerance: .lightFrost,
                waterNeed: .moderate,
                sowOffset: 45,
                transplantOffset: 0,
                harvestWindow: 14,
                companions: ["Carrot", "Corn", "Radish", "Turnip"],
                antagonists: ["Onion", "Garlic"],
                sfgPerSquare: 16,
                matureHeight: 120,
                matureWidth: 5
            ),
            Variety(
                name: "Radish 'French Breakfast'",
                family: "Brassicaceae",
                category: .root,
                spacing: 3,
                depth: 1,
                daysToMature: 25,
                sunReq: .partialSun,
                moistureReq: .moderate,
                frostTolerance: .moderateFrost,
                waterNeed: .moderate,
                sowOffset: 30,
                transplantOffset: 0,
                harvestWindow: 14,
                companions: ["Lettuce", "Pea", "Carrot"],
                antagonists: ["Potato"],
                sfgPerSquare: 16,
                matureHeight: 15,
                matureWidth: 3
            ),
            Variety(
                name: "Onion 'Red Wine'",
                family: "Alliaceae",
                category: .allium,
                spacing: 10,
                depth: 1,
                daysToMature: 100,
                sunReq: .fullSun,
                moistureReq: .low,
                frostTolerance: .moderateFrost,
                waterNeed: .low,
                sowOffset: 90,
                transplantOffset: 0,
                harvestWindow: 30,
                companions: ["Carrot", "Beet", "Lettuce"],
                antagonists: ["Bean", "Pea", "Asparagus"],
                sfgPerSquare: 16,
                matureHeight: 30,
                matureWidth: 10
            ),
        ]
    }
}

/// JSON wrapper for the bundled plant database.
struct VarietyListWrapper: Codable {
    let varieties: [Variety]
    let version: String
    let source: String

    enum CodingKeys: String, CodingKey {
        case varieties
        case version
        case source
    }
}
