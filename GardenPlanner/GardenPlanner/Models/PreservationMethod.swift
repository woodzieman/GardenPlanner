import Foundation

/// How much work a preservation project is. Drives the badge in the library so
/// a Saturday afternoon of canning isn't mistaken for "throw it in the freezer".
enum PreservationEffort: String, Codable, CaseIterable {
    case easy
    case moderate
    case project

    var label: String {
        switch self {
        case .easy: "Easy"
        case .moderate: "Half a day"
        case .project: "Project"
        }
    }

    /// Ordering used to sort methods easiest-first.
    var rank: Int {
        switch self {
        case .easy: 0
        case .moderate: 1
        case .project: 2
        }
    }
}

/// One preservation approach — freezing, pressure canning, fermenting, drying…
///
/// The technique owns the *general* how-to (equipment, rules, safety) so the
/// per-plant entries in `PreservationLibrary` only carry the specifics: prep,
/// blanch minutes, jar sizes, salt percentage, storage temperature. That split
/// is what keeps 159 varieties from each repeating the pressure-canner lecture.
enum PreservationTechnique: String, Codable, CaseIterable, Identifiable {
    case freezing
    case pressureCanning
    case waterBathCanning
    case fermenting
    case vinegarPickling
    case dehydrating
    case curing
    case coldStorage
    case sugarPreserving
    case infusedVinegar
    case infusedOil
    case seedSaving
    case airDrying
    case dividing

    var id: String { rawValue }

    /// Human-readable name used in lists and detail headers.
    var label: String {
        switch self {
        case .freezing: "Freezing"
        case .pressureCanning: "Pressure canning"
        case .waterBathCanning: "Water-bath canning"
        case .fermenting: "Lacto-fermentation"
        case .vinegarPickling: "Vinegar pickling"
        case .dehydrating: "Dehydrating"
        case .curing: "Curing & dry storage"
        case .coldStorage: "Cold storage"
        case .sugarPreserving: "Jams, jellies & syrups"
        case .infusedVinegar: "Infused vinegars"
        case .infusedOil: "Herb oils"
        case .seedSaving: "Seed saving"
        case .airDrying: "Air-drying"
        case .dividing: "Dividing & overwintering"
        }
    }

    /// SF Symbol used by the library rows and technique guide.
    var systemImage: String {
        switch self {
        case .freezing: "snowflake"
        case .pressureCanning: "flame.fill"
        case .waterBathCanning: "water.waves"
        case .fermenting: "bubble.left.and.bubble.right"
        case .vinegarPickling: "drop.triangle"
        case .dehydrating: "wind"
        case .curing: "archivebox"
        case .coldStorage: "refrigerator"
        case .sugarPreserving: "cube.fill"
        case .infusedVinegar: "cup.and.saucer.fill"
        case .infusedOil: "drop.fill"
        case .seedSaving: "circle.dotted"
        case .airDrying: "leaf"
        case .dividing: "arrow.left.arrow.right"
        }
    }

    /// One-line description shown under the technique name in the guide list.
    var blurb: String {
        switch self {
        case .freezing:
            "Fastest method that keeps fresh flavor. Blanch most vegetables first, or enzymes keep working in the freezer."
        case .pressureCanning:
            "The only safe way to can low-acid foods. 240–250 °F destroys botulism spores that boiling water never reaches."
        case .waterBathCanning:
            "For high-acid foods only — fruit, pickles, acidified tomatoes. Never use it for plain vegetables or meats."
        case .fermenting:
            "Salt pushes out water and invites lactic-acid bacteria while keeping spoilage organisms out."
        case .vinegarPickling:
            "Vinegar below pH 4.6 makes even low-acid vegetables safe to store — the acid does the work heat can't."
        case .dehydrating:
            "Removes the water microbes need. Slow, low heat; done means brittle or leathery with no cool moisture left."
        case .curing:
            "Hardens skins and seals wounds before dry storage — garlic necks, onion skins, squash rinds, sweet-potato callus."
        case .coldStorage:
            "No processing at all: the right temperature and humidity simply slows a crop down for months."
        case .sugarPreserving:
            "Sugar plus acid plus heat. Jams and syrups keep by water activity, not by canning alone."
        case .infusedVinegar:
            "Vinegar's acidity preserves whatever flavor you steep in it. Shelf-stable and fridge-stable."
        case .infusedOil:
            "Flavor only — oil is a low-acid, oxygen-free environment. Refrigerate or freeze; never store at room temperature."
        case .seedSaving:
            "Letting a crop finish so next season starts free. Dry to brittle, then cool, dark and airtight."
        case .airDrying:
            "Hang or lay stems where air moves and light is indirect. For flowers, teas, and potpourri."
        case .dividing:
            "Clump plants and bulblets are free copies of the parent plant — lift, split, replant."
        }
    }

    /// True when the technique relies on a canner (and therefore on tested
    /// times, pressures, and headspace). Drives the safety banner in the UI.
    var isCanning: Bool {
        self == .pressureCanning || self == .waterBathCanning
    }
}

/// The general how-to for one technique: what you need, the rules that apply to
/// every plant, and the safety notes that go with them.
struct PreservationTechniqueGuide: Identifiable, Hashable {
    let technique: PreservationTechnique
    let overview: String
    let equipment: [String]
    let steps: [String]
    let safety: [String]

    var id: String { technique.rawValue }
}

/// A specific preservation project for one plant — e.g. "Pressure-can green
/// beans" with its own prep, process time, headspace, and shelf life.
struct PreservationMethod: Identifiable, Codable, Hashable {
    /// Stable slug (`"tomatoes.freezing"`) so lists keep identity across loads.
    let id: String
    let plantName: String
    let technique: PreservationTechnique
    let title: String
    let summary: String
    /// Numbered how-to. Every step is one action.
    let steps: [String]
    let shelfLife: String
    /// Where it lives and at what temperature/humidity.
    let storage: String
    var equipment: [String] = []
    /// Warnings specific to this method (acidification, botulism, toxicity).
    var safety: [String] = []
    /// "About 8 pints from 10 lb" — helps plan jar counts before harvest.
    var yieldNote: String? = nil
    /// When the crop is at its best for this project.
    var season: String? = nil
    var effort: PreservationEffort = .easy

    /// Convenience for building an id from the plant and technique.
    static func makeID(plant: String, technique: PreservationTechnique) -> String {
        "\(plant.lowercased()).\(technique.rawValue)"
    }
}
