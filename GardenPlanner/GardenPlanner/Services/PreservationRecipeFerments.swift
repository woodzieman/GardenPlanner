import Foundation

/// Fermentation factories for `PreservationRecipe` (split out of the original
/// single file; each factory assembles the technique's general steps and
/// injects the crop's specifics, so a method reads as a complete how-to).
extension PreservationRecipe {
    // MARK: - Fermentation

    /// Lacto-fermentation. `saltPercent` is by weight of the vegetables (dry
    /// salting) or of the water (brine) — the caller names which in `saltNote`.
    static func ferment(
        _ plant: String,
        prep: String,
        saltPercent: Double,
        saltNote: String,
        brine: Bool = false,
        days _: String = "5–10 days at 65–72 °F",
        finish: String,
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .easy,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        let saltGrams = Int((saltPercent * 10).rounded()) // g per 100 g
        var steps = [
            "Weigh the prepped vegetables before salting — fermentation salt is a percentage of weight, not a scoop.",
            prep,
            """
            Mix in \(String(format: "%.1f", saltPercent))% salt by weight (\(saltGrams) g per 100 g of \(brine ?
                "water" : "vegetable")). \
            \(
                saltNote
            ) Use pickling or canning salt; iodized table salt and anything with anti-caking agents makes the brine cloudy and the texture soft.
            """,
        ]

        if brine {
            steps
                .append(
                    "Stir until the salt dissolves, then pour the brine over the vegetables so they are completely covered."
                )
        } else {
            steps
                .append(
                    "Massage or stamp the salt in for 5–10 minutes until the vegetables release their own liquid and shrink by about a quarter."
                )
        }

        steps.append(contentsOf: extraSteps)
        steps.append(
            """
            Pack everything under the liquid with a weight, a fermentation plate, or a small ziplock pushed \
            down inside the jar. Any vegetable floating above the brine is where mold starts.
            """
        )
        steps.append("Loosely cap or use an airlock, and burp the jar daily if capped — fermentation builds gas.")
        steps
            .append(
                "Ferment at 65–72 °F out of direct sun. Above 75 °F it goes soft and sour fast; below 60 °F it stalls."
            )
        steps.append("Taste after day 5 and keep going until it's as sour as you like.")
        steps.append(finish)

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .fermenting),
            plantName: plant,
            technique: .fermenting,
            title: "Ferment \(plant.lowercased())",
            summary: "Salt selects for lactic-acid bacteria and keeps spoilage organisms out. No canner, no added water needed if you salt by weight.",
            steps: steps,
            shelfLife: "Weeks to months refrigerated; flavor keeps evolving",
            storage: "Move to the fridge once it's sour enough — cold slows fermentation so it doesn't blow out or over-soften.",
            equipment: [
                "Wide-mouth jar or crock",
                "Fermentation weights (or a cabbage leaf + small jar)",
                "Scale",
                "Airlock optional",
            ],
            safety: [
                "Keep everything submerged. Brine is the only thing standing between you and surface mold.",
                "Surface mold (a dry, fuzzy layer) can be skimmed off with room below still firm and smelling clean; if the vegetables are soft, slimy, or smell like rot, compost the whole batch.",
                "Never can a ferment in a water bath to 'make it shelf-stable' — that kills the culture and the crunch, and the acid level is untested.",
                "Cloudy brine and tangy smell are normal; pink or rainbow discoloration is not — toss it.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }

    // MARK: - Vinegar pickling

    /// Quick (refrigerator) or processed vinegar pickles. `processMinutes` nil
    /// means refrigerator pickles only.
    static func pickle(
        _ plant: String,
        prep: String,
        brine: String,
        processMinutes: Int? = nil,
        headspace: String = "1/2 inch",
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .moderate,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        var steps = [
            "Wash jars, lids, and bands; keep them hot until filling.",
            prep,
            """
            Combine the brine and bring it to a boil so the salt and vinegar fully integrate: \(brine). \
            Only use vinegar labeled 5% acidity — weaker vinegar is the single most common pickle-spoilage cause.
            """,
        ]
        steps.append(contentsOf: extraSteps)
        steps
            .append(
                "Pack jars with aromatics, fill with boiling brine leaving \(headspace) of headspace, and remove air bubbles with a chopstick."
            )

        if let processMinutes {
            steps.append(
                """
                Process in a boiling-water canner for \(processMinutes) minutes, timing from a rolling boil and \
                adding time for altitude (+5 min at 1,001–3,000 ft, +10 at 3,001–6,000, +15 at 6,001–8,000, +20 at 8,001–10,000).
                """
            )
            steps
                .append(
                    "Cool undisturbed 12–24 hours, check seals, label, and store. For crisp pickles, wait 2–3 weeks before opening — the garlic and dill need the time."
                )
        } else {
            steps
                .append(
                    "Cool to room temperature, cap, and refrigerate. These keep for months cold but are not shelf-stable."
                )
            steps.append("Eat after 3–5 days once the brine has clouded and the flavor has mellowed.")
        }

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .vinegarPickling),
            plantName: plant,
            technique: .vinegarPickling,
            title: "Pickle \(plant.lowercased())",
            summary: "Vinegar below pH 4.6 makes even low-acid vegetables safe to store — the acid does the work heat can't.",
            steps: steps,
            shelfLife: processMinutes == nil ? "Months refrigerated" :
                "At least 3 months in the pantry; best within a year",
            storage: processMinutes == nil
                ? "Refrigerator door or shelf, always cold."
                : "Cool, dark pantry. Refrigerate opened jars.",
            equipment: [
                "Non-reactive jar (glass, not aluminum)",
                "Pickling or canning salt",
                "5% acidity vinegar",
                "Boiling-water canner (for shelf-stable jars)",
            ],
            safety: [
                "Use only tested ratios — don't cut vinegar, salt, or the brine volume in half 'to taste'. Acid percentage is a safety boundary, not a flavor dial.",
                "Never add low-acid vegetables (onions, peppers, garlic) in quantities that displace the brine without adjusting the recipe.",
                "Oil, dairy, flour, and thickeners don't belong in a processed pickle jar.",
                "Refrigerator pickles must stay refrigerated; if they soften or smell off, discard.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }
}
