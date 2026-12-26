import Foundation

/// Storage factories for `PreservationRecipe` (split out of the original
/// single file; each factory assembles the technique's general steps and
/// injects the crop's specifics, so a method reads as a complete how-to).
extension PreservationRecipe {
    // MARK: - Cold storage (no processing)

    /// Store a crop raw at the right temperature and humidity.
    static func coldStore(
        _ plant: String,
        prep: String,
        temperature: String,
        humidity: String,
        shelfLife: String,
        place: String,
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .easy,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        let steps = [
            "Harvest in the cool of the morning, and skip anything damaged or split — wounds are where storage rot starts.",
            prep,
        ] + extraSteps + [
            "Pack loosely in a container that allows airflow: a crate, a perforated bag, or a crisper drawer. Never seal wet produce in plastic.",
            "Store at \(temperature) with \(humidity) humidity, in \(place).",
            "Check the storage weekly and remove anything that softens or moldy — rot moves crop to crop in a shared space.",
        ]

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .coldStorage),
            plantName: plant,
            technique: .coldStorage,
            title: "Store \(plant.lowercased()) cold",
            summary: "No processing at all — the right temperature and humidity simply slow the crop down for as long as it will hold.",
            steps: steps,
            shelfLife: shelfLife,
            storage: "\(temperature), \(humidity) humidity, in \(place).",
            equipment: [
                "Crisper drawer, cellar, or unheated space",
                "Perforated bags or crates",
                "Thermometer and hygrometer",
            ],
            safety: [
                "Cold storage slows spoilage; it doesn't stop it. Anything slimy, wrinkled, or smelling off belongs in the compost.",
                "Keep produce away from ethylene-sensitive neighbors where it matters (herbs and leafy greens near apples or melons).",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }

    // MARK: - Jams, jellies & syrups

    /// Sugar-preserved product. `processMinutes` nil = freezer/refrigerator keep.
    static func sugarPreserve(
        _ plant: String,
        prep: String,
        ratioNote: String,
        processMinutes: Int? = nil,
        headspace: String = "1/4 inch",
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .moderate,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        var steps = [
            "Wash jars, lids, and bands; keep them hot until filling.",
            prep,
            ratioNote,
        ]
        steps.append(contentsOf: extraSteps)

        if let processMinutes {
            steps.append(
                """
                Ladle into hot jars leaving \(headspace), wipe the rims, and finger-tighten the bands. Process in a \
                boiling-water canner for \(processMinutes) minutes from a rolling boil, adding time for altitude \
                (+5 min at 1,001–3,000 ft, +10 at 3,001–6,000, +15 at 6,001–8,000, +20 at 8,001–10,000).
                """
            )
            steps
                .append(
                    "Cool undisturbed 12–24 hours, check seals, label, and store. Let jams set fully before opening — usually a day."
                )
        } else {
            steps
                .append(
                    "Ladle into freezer-safe containers leaving 1/2 inch headspace for expansion, label, and freeze. Refrigerator jams keep a month; frozen keep a year."
                )
        }

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .sugarPreserving),
            plantName: plant,
            technique: .sugarPreserving,
            title: processMinutes == nil ? "Freezer jam from \(plant.lowercased())" :
                "Make \(plant.lowercased()) jam or jelly",
            summary: "Sugar binds water so microbes can't use it, and acid plus heat finish the job. Follow a tested ratio — sugar is part of the preservation, not just the sweetness.",
            steps: steps,
            shelfLife: processMinutes == nil ? "A year frozen; a month refrigerated" : "12–18 months in the pantry",
            storage: processMinutes == nil ? "Freezer at 0 °F, or the fridge for what you'll use soon."
                : "Cool, dark pantry. Refrigerate after opening.",
            equipment: [
                "Wide heavy pot (jelly-cake pan for jelly)",
                "Jar funnel and lifter",
                "Thermometer or candy thermometer",
                "Boiling-water canner (for pantry jams)",
            ],
            safety: [
                "Don't halve the sugar or skip the acid 'to taste' in a recipe meant for canning — sugar and acid are part of the safety margin.",
                "If a jar's seal fails, reprocess within 24 hours or move it to the fridge and eat it first.",
                "Freezer jams need a freezer-safe container with headspace; glass expands and cracks.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }

    // MARK: - Infused vinegar

    static func infusedVinegar(
        _ plant: String,
        prep: String,
        steepWeeks: String = "2–4 weeks",
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .easy,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        var steps = [
            "Use only dried or freshly washed-and-dried plant material. Any water in the jar dilutes the acid and invites spoilage.",
            prep,
            """
            Fill a clean jar about halfway with the dried material, then cover with 5% acidity vinegar, \
            leaving 1/2 inch headspace. Push the material down so nothing floats above the liquid.
            """,
        ]
        steps.append(contentsOf: extraSteps)
        steps.append("Cap and steep at room temperature in the dark for \(steepWeeks), shaking gently every few days.")
        steps
            .append(
                "Strain through cheesecloth, squeeze well, funnel into a clean bottle, and label with the crop and the date."
            )
        steps
            .append(
                "Store in a cool, dark place. Flavored vinegars keep for a year or more; the vinegar is the preservative."
            )

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .infusedVinegar),
            plantName: plant,
            technique: .infusedVinegar,
            title: "Infuse vinegar with \(plant.lowercased())",
            summary: "Vinegar's acidity preserves whatever you steep in it, so this is one of the few flavorings that's genuinely shelf-stable.",
            steps: steps,
            shelfLife: "A year or more",
            storage: "Cool and dark, in a glass bottle or jar. No refrigeration needed.",
            equipment: [
                "Glass jar with a non-metal lid",
                "5% acidity vinegar",
                "Cheesecloth or fine strainer",
                "Labels",
            ],
            safety: [
                "Stick to 5% acidity vinegar. Weaker vinegar lowers the acid enough that stored garlic or herbs can become a risk.",
                "Never infuse fresh garlic, fresh herbs, or chili paste in oil at room temperature — that's a botulism setup, not a flavoring.",
                "If the vinegar gets cloudy, hazy, or smells off, discard it; a proper infusion stays clear.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }

    // MARK: - Herb oils (refrigerate or freeze)

    static func infusedOil(
        _ plant: String,
        prep: String,
        shelfNote: String,
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .easy,
        notes: [String] = []
    ) -> PreservationMethod {
        let steps = [
            "Wash the herbs and dry them completely — any water plus oil is a botulism risk, not just a spoilage one.",
            prep,
            "Cover with a neutral or olive oil in a clean jar, gently heat the oil to about 180 °F if you want a faster infusion, then cool.",
            "Steep at room temperature for a few hours (or overnight in the fridge for a milder flavor), then strain through cheesecloth into a clean bottle.",
            shelfNote,
        ]

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .infusedOil),
            plantName: plant,
            technique: .infusedOil,
            title: "Herb oil from \(plant.lowercased())",
            summary: "A flavoring, not a preservation method. Oil is low-acid and oxygen-free — exactly the conditions C. botulinum needs — so this one has strict rules.",
            steps: steps,
            shelfLife: "Days refrigerated; months frozen",
            storage: "Refrigerator, in a sealed jar, and use within the window above. Freeze in ice-cube trays to keep portions.",
            equipment: [
                "Clean glass jar",
                "Cheesecloth",
                "Ice-cube tray (for freezing)",
                "Refrigerator thermometer if you're tracking temps",
            ],
            safety: [
                "Never store garlic- or herb-in-oil at room temperature. Refrigerate and use within a few days, or freeze.",
                "If you must keep it longer, acidify the garlic or herbs first (a citric acid solution, then dry) — an unacidified infusion in oil is a documented botulism vehicle.",
                "Discard any oil that gets cloudy, thick, or smells rancid; never taste it to check.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }

    // MARK: - Seed saving

    /// Save seed from a crop. `wetSeed` handles the ferment-and-rinse step that
    /// tomato, cucumber, and melon seed need before drying.
    static func saveSeed(
        _ plant: String,
        prep _: String,
        harvest: String,
        drying: String,
        wetSeed: Bool = false,
        shelfLife: String = "1–5 years depending on species, stored cool and dry",
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .easy,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        var steps = [
            "Choose your best plant — healthy, true to type, and free of disease. Seed saved from a weak plant carries its weaknesses forward.",
            harvest,
        ]

        if wetSeed {
            steps.append(
                """
                Squeeze the seed and its gel into a jar, add a splash of water, and let it ferment 2–3 days at \
                room temperature until a mold layer forms on top. That fermentation strips the germination-inhibiting \
                coating. Stir daily; the good seed sinks.
                """
            )
            steps
                .append(
                    "Pour off the floaters and mold, rinse the good seed thoroughly in a strainer, and spread it thin on a screen or coffee filter to dry."
                )
        }
        steps.append(contentsOf: extraSteps)

        steps.append(drying)
        steps
            .append(
                "Test a few seeds by pressing them: if they snap rather than bend, they're dry enough to store. Bendy seed will mold in the jar."
            )
        steps
            .append(
                "Label with the variety and the date, then store in an airtight container — a jar with a silica pack, in the fridge or a cool dark cupboard."
            )
        steps.append("Write down germination rate next season so you know whether to sow thick or thin.")

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .seedSaving),
            plantName: plant,
            technique: .seedSaving,
            title: "Save \(plant.lowercased()) seed",
            summary: "Let the crop finish past eating-stage, then dry it to brittle and keep it cool and airtight. Free seed, and seed you know performs in your garden.",
            steps: steps,
            shelfLife: shelfLife,
            storage: "Airtight, cool (40–50 °F), and dark, with a desiccant packet. Warm and humid is what kills viability.",
            equipment: [
                "Paper envelopes or paper bags (never plastic)",
                "Screens or coffee filters for drying",
                "Airtight jar",
                "Silica gel or uncooked rice for desiccant",
                "Labels",
            ],
            safety: [
                "Don't save seed from hybrid (F1) varieties — the offspring won't come true.",
                "Never save seed from a plant that showed disease; seed-borne pathogens carry straight into next season.",
                "Isolate cross-pollinating crops (squash, brassicas, corn) or bag flowers so your seed isn't a mutant.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }

    // MARK: - Dividing & overwintering

    /// Multiply a clump or save bulbs/tubers for next season.
    static func divide(
        _ plant: String,
        prep: String,
        when: String,
        replant: String,
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .easy,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        let steps = [
            when,
            prep,
        ] + extraSteps + [replant]

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .dividing),
            plantName: plant,
            technique: .dividing,
            title: "Divide and replant \(plant.lowercased())",
            summary: "Clump perennials get woody and stop producing at the center; splitting them is free propagation and usually brings vigor back.",
            steps: steps,
            shelfLife: "Replanted divisions grow next season; lifted bulbs/tubers store for winter",
            storage: "Replant divisions at the same depth they grew before. Store lifted bulbs cool, dry, and dark until planting time.",
            equipment: [
                "Garden fork or two pitchforks",
                "Sharp knife for tough clumps",
                "Hoe or trowel",
                "Water for deep soaker-in",
            ],
            safety: [
                "Divide when the plant is not in flower or fruiting — a plant spending energy on bloom recovers slowly.",
                "Discard any section that is rotting, hollow, or diseased; only replant the firm outer pieces.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }
}
