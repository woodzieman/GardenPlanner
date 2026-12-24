import Foundation

// MARK: - Preservation library
//
// The single entry point over the curated preservation data. Nine family
// tables ship with the app (nightshades, brassicas, roots & alliums, gourds,
// legumes, leafy greens, herbs, fruit, fresh-market vegetables — one file
// per family in `Services/Preservation*Data.swift`) — and three crops (Kale,
// Collards, Mustard Greens) are keyed in *both* tables, so merging the
// dictionaries naively would have silently dropped one table's entries. This
// type merges them by technique instead: a crop present in both keeps every
// distinct method from either side, so nothing is lost and the result does
// not depend on table order.
//
// Everything here is offline and derived from static data — no server, no user
// input — so the catalog is one lazily-built dictionary.

enum PreservationLibrary {

    // MARK: Merged catalog

    /// Every curated method, keyed by the exact common name used in
    /// `plants.json`. Merged from all nine family tables (see file header).
    static let catalog: [String: [PreservationMethod]] = {
        var merged: [String: [PreservationMethod]] = [:]

        for table in [PreservationNightshadesData.entries,
                      PreservationBrassicasData.entries,
                      PreservationRootsData.entries,
                      PreservationGourdsData.entries,
                      PreservationLegumesData.entries,
                      PreservationLeafyGreensData.entries,
                      PreservationHerbsData.entries,
                      PreservationFruitData.entries,
                      PreservationFreshMarketData.entries] {
            for (plant, methods) in table {
                var existing = merged[plant] ?? []
                // Union by technique: the first table to offer a technique wins,
                // later tables only contribute techniques it did not have.
                for method in methods where !existing.contains(where: { $0.technique == method.technique }) {
                    existing.append(method)
                }
                merged[plant] = existing
            }
        }

        return merged
    }()

    /// Plant names with at least one curated method, sorted.
    static var plantNames: [String] { catalog.keys.sorted() }

    /// How many plants the catalog covers.
    static var plantCount: Int { catalog.count }

    /// Total method count across the catalog.
    static var methodCount: Int { catalog.values.reduce(0) { $0 + $1.count } }

    // MARK: Lookup

    /// Curated methods for one plant, or nil when nothing is curated for it.
    ///
    /// Exact match first (the database keys are exact), then case-insensitive,
    /// so a hand-typed or CloudKit-renamed name still resolves instead of
    /// showing an empty library.
    static func methods(for plantName: String) -> [PreservationMethod]? {
        if let exact = catalog[plantName] { return exact }
        let lowered = plantName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lowered.isEmpty else { return nil }
        return catalog.first { $0.key.lowercased() == lowered }?.value
    }

    /// Whether a plant has its own curated entries, as opposed to only a
    /// category stand-in.
    static func hasCuratedMethods(for plantName: String) -> Bool {
        catalog[plantName] != nil
    }

    /// The plant whose methods stand in for an uncategorised variety, or nil
    /// when the category has no sensible representative.
    ///
    /// Deliberately incomplete: flowers, `.vegetable`, and `.other` have no
    /// single stand-in, and guessing one would put advice for the wrong plant
    /// in front of the user. Those categories return nil and the caller says so.
    static func representativePlant(for category: PlantCategory) -> String? {
        switch category {
        case .nightshade: return "Tomatoes"
        case .brassica:   return "Broccoli"
        case .root:       return "Carrots"
        case .allium:     return "Onions"
        case .legume:     return "Green Beans (Bush)"
        case .gourd,
             .cucurbit:   return "Summer Squash (Zucchini)"
        case .leafyGreen: return "Spinach"
        case .herb:       return "Basil"
        case .fruit:      return "Strawberries (June-bearing)"
        case .flower,
             .vegetable,
             .other:      return nil
        }
    }

    /// What a resolved lookup actually is — so the UI can be honest about
    /// whether it is showing this crop's own guidance or a category stand-in.
    struct PreservationSuggestion {
        let methods: [PreservationMethod]
        /// The plant the methods were written for. Differs from the queried
        /// name only when a category fallback was used.
        let writtenFor: String
        /// True when `writtenFor` is the queried plant itself.
        let isExact: Bool

        /// Short one-liner for list rows: "Freezing, or dehydrating".
        var techniqueSummary: String {
            let labels = methods.map(\.technique.label)
            guard let first = labels.first else { return "No curated method" }
            if labels.count == 1 { return first }
            if labels.count == 2 { return "\(first), or \(labels[1].lowercased())" }
            return labels.dropLast().joined(separator: ", ") + ", or \(labels[labels.count - 1].lowercased())"
        }
    }

    /// Resolve a plant name (with category fallback) to methods, reporting
    /// whether they are that plant's own.
    static func suggestion(for plantName: String, category: PlantCategory?) -> PreservationSuggestion? {
        if let own = methods(for: plantName) {
            return PreservationSuggestion(methods: own, writtenFor: plantName, isExact: true)
        }
        guard let category,
              let representative = representativePlant(for: category),
              let fallback = catalog[representative] else { return nil }
        return PreservationSuggestion(methods: fallback,
                                      writtenFor: representative,
                                      isExact: false)
    }

    // MARK: Techniques

    /// Every technique the catalog actually uses, most-used first. Keeps a
    /// guide list from offering fourteen methods when only some appear.
    static var techniquesUsed: [PreservationTechnique] {
        var counts: [PreservationTechnique: Int] = [:]
        for methods in catalog.values {
            for method in methods { counts[method.technique, default: 0] += 1 }
        }
        return counts.keys.sorted {
            let left = (counts[$0] ?? 0, $0.rawValue)
            let right = (counts[$1] ?? 0, $1.rawValue)
            return left > right
        }
    }

    /// Methods across the whole catalog that use one technique.
    static func methods(using technique: PreservationTechnique) -> [PreservationMethod] {
        catalog.values
            .flatMap { $0 }
            .filter { $0.technique == technique }
            .sorted { $0.plantName < $1.plantName }
    }

    /// Techniques that need a canner — the safety-critical ones. A wrong time
    /// or pressure here is a botulism risk, not a quality complaint, so the UI
    /// banners these hardest.
    static var canningTechniques: [PreservationTechnique] {
        PreservationTechnique.allCases.filter(\.isCanning)
    }

    // MARK: Sources

    /// Where the numbers come from, shown in the library's About row. Process
    /// times, pressures, salt percentages, and acidification rules are only
    /// defensible because they trace back to a published source.
    static let sources: [String] = [
        "USDA Complete Guide to Home Canning, Agriculture Handbook No. 53 — "
            + "pressure-canner times, altitudes, and acidification.",
        "National Center for Home Food Preservation (nchfp.uga.edu) — the "
            + "current edition of the USDA guide, including blanch times and "
            + "freezer packing.",
        "NCHFP, So Easy to Preserve — water-bath times and pickling ratios.",
        "University of Minnesota Extension — fermentation salt percentages "
            + "and cold-storage humidity ranges.",
    ]
}
