import Foundation

/// Builds `PreservationMethod` records from plant-specific parameters.
///
/// The safety-critical numbers live here, once, rather than being retyped into
/// 159 variety entries: pressure-canner pressures, water-bath altitude adds,
/// tomato acidification, blanching rules, fermentation salt percentages,
/// drying temperatures. All values are USDA / National Center for Home Food
/// Preservation guidance (see `PreservationLibrary.sources`).
///
/// Each factory assembles the general steps for its technique and injects the
/// crop's specifics (prep, blanch minutes, process time, storage temperature),
/// so a method always reads as a complete how-to instead of a fragment.
enum PreservationRecipe {

    // MARK: - Freezing

    /// Blanch-then-freeze. `blanchMinutes` is the NCHFP water-blanch time; pass
    /// `nil` for crops that don't need it (tomatoes, onions, peppers raw-pack,
    /// herbs) — and for crops the NCHFP table lists as "cook" instead.
    static func freeze(
        _ plant: String,
        prep: String,
        blanchMinutes: Int?,
        pack: String,
        shelfLife: String = "8–12 months at 0 °F",
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .easy,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        var steps = [
            "Harvest in the cool of morning and get the crop into the freezer or fridge the same day — field heat is what shortens freezer life.",
            prep,
        ]

        if let blanchMinutes {
            steps.append(
                """
                Blanch: bring a pot of water to a rolling boil (about 1 gallon per pound), lower the \
                basket in, and time it from the moment the water returns to a boil — \(blanchMinutes) \(blanchMinutes == 1 ? "minute" : "minutes"). \
                If the water doesn't come back to a boil within a minute, the pot is too full; blanch in smaller batches.
                """
            )
            steps.append(
                """
                Chill immediately in ice water for the same \(blanchMinutes) \(blanchMinutes == 1 ? "minute" : "minutes") — \
                stopping the cooking is what keeps the color and texture. Thin leaves (spinach, herbs) need only about half that.
                """
            )
            steps.append("Drain well and pat dry; wet packs freeze into one solid block and frost over.")
        } else {
            steps.append("No blanch needed for this crop — blanching would turn it to mush. Work fast so it goes into the freezer while still cold.")
        }

        steps.append(contentsOf: extraSteps)
        steps.append(pack)
        steps.append("Press out as much air as you can, then label with the crop and the date. An unlabeled bag of frozen something is a lost bag.")
        steps.append("Freeze at 0 °F or below. Quality holds best within the shelf-life window below; it stays safe longer than that.")

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .freezing),
            plantName: plant,
            technique: .freezing,
            title: "Freeze \(plant.lowercased())",
            summary: "The fastest way to keep a glut, and the one that holds the most fresh flavor — if you blanch first.",
            steps: steps,
            shelfLife: shelfLife,
            storage: "Freezer at 0 °F or below. Stack bags flat so they thaw and stack evenly; don't crowd the freezer during a big harvest.",
            equipment: ["Freezer-safe bags or vacuum bags", "Pot or steamer basket", "Ice-water bath", "Marker for labels"],
            safety: [
                "Freezing does not kill bacteria or enzymes — it only pauses them. That's why blanching comes first for most vegetables.",
                "Never refreeze a vegetable that has fully thawed and warmed up; texture and safety both degrade.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }

    // MARK: - Pressure canning

    /// Pressure-can a low-acid food. Times are USDA-tested for pints and
    /// quarts; the canner pressure line covers altitude, which is where home
    /// canners most often go wrong.
    static func pressureCan(
        _ plant: String,
        prep: String,
        pack: String,
        pintMinutes: Int,
        quartMinutes: Int,
        headspace: String = "1 inch",
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .project,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        let steps: [String] = [
            "Wash jars, lids, and bands in hot soapy water and keep them hot until filling — cold jars into hot food crack.",
            prep,
            pack,
            """
            Leave \(headspace) of headspace, wipe the rim clean with a vinegar-dampened cloth, and apply lids \
            finger-tight. Over-tightening stops air from venting and causes false seals.
            """,
            """
            Load the canner, add the water the maker specifies, and vent for a full 10 minutes before you \
            pressurize. Trapped air inside the canner means a lower temperature than the gauge claims.
            """,
            """
            Pressurize: a dial-gauge canner runs at 11 psi at 0–2,000 feet and gains 1 psi for every 2,000 feet \
            above that; a weighted-gauge canner runs at 15 psi above 1,000 feet. Start your timer only once the \
            canner holds pressure steadily.
            """,
            "Process for \(pintMinutes) minutes for pints or \(quartMinutes) minutes for quarts (times are for a full canner at pressure).",
            "Turn off the heat and let the canner depressurize on its own — never run it cold or lift the weight. Pull the jars out only when the gauge reads zero.",
            "Set jars on a towel away from drafts and let them sit undisturbed 12–24 hours. Don't retighten bands or nudge them.",
            "Check seals by pressing the center of each lid: it should not flex up and down. Wipe jars, label with crop and date, and drop the bands.",
        ] + extraSteps

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .pressureCanning),
            plantName: plant,
            technique: .pressureCanning,
            title: "Pressure-can \(plant.lowercased())",
            summary: "The only safe way to shelf-stable low-acid vegetables. A boiling-water bath never reaches the 240–250 °F that botulism spores need destroyed.",
            steps: steps,
            shelfLife: "12–18 months for best quality; keep it that long and label the year",
            storage: "Cool (50–70 °F), dark, and dry, with air around the jars. Bright light fades color and heat dulls quality.",
            equipment: ["Dial- or weighted-gauge pressure canner (never a boilerless 'percolator')", "Jar funnel and lid lifter", "Headspace ruler or magnet", "Timer"],
            safety: [
                "Botulism risk: low-acid foods (vegetables, meats, soups) MUST be pressure-canned. A water-bath bath is not a substitute at any altitude.",
                "Altitude matters for pressure, not time: add 1 psi per 2,000 feet above 2,000 feet with a dial gauge.",
                "Discard any jar with a broken seal, spurting liquid, off smell, or bulging lid — do not taste-test to find out.",
                "Never dry-can raw vegetables; it is an unsafe practice with no tested process behind it.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }

    // MARK: - Water-bath canning

    /// Water-bath can a high-acid food. `acidified` toggles the lemon juice /
    /// citric acid step that tomatoes, tomatillos, and some fruits require.
    static func waterBath(
        _ plant: String,
        prep: String,
        pack: String,
        minutes: Int,
        headspace: String = "1/2 inch",
        acidified: Bool = false,
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .moderate,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        var steps = [
            "Wash jars, lids, and bands in hot soapy water; keep them hot until you fill them.",
            prep,
        ]

        if acidified {
            steps.append(
                """
                Acidify every jar before filling: 1 tablespoon bottled lemon juice or 1/4 teaspoon citric acid \
                per pint, 2 tablespoons or 1/2 teaspoon per quart. Vinegar (5%) works too but flattens flavor. \
                This step is not optional — it is what makes the fruit safe in a boiling-water bath.
                """
            )
        }

        steps.append(contentsOf: extraSteps)
        steps.append(pack)
        steps.append(
            """
            Leave \(headspace) of headspace, wipe the rim, and apply lids finger-tight. Fill the canner with \
            water to come 1–2 inches over the jars and bring it to a gentle simmer before loading.
            """
        )
        steps.append(
            """
            Time the process from the moment the water returns to a rolling boil — \(minutes) minutes for this \
            crop. Add time for altitude: +5 minutes at 1,001–3,000 feet, +10 at 3,001–6,000, +15 at 6,001–8,000, \
            +20 at 8,001–10,000.
            """
        )
        steps.append("Lift jars out with a lifter, stand them on a towel, and leave them undisturbed 12–24 hours.")
        steps.append("Check seals (lid center stays down and doesn't click), then wash, label with crop and date, and store without bands.")

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .waterBathCanning),
            plantName: plant,
            technique: .waterBathCanning,
            title: "Water-bath can \(plant.lowercased())",
            summary: "For high-acid foods only. The bath reaches 212 °F, which is enough for acid and mold — not for botulism spores.",
            steps: steps,
            shelfLife: "12–18 months for best quality",
            storage: "Cool (50–70 °F), dark, dry, with air around the jars.",
            equipment: ["Boiling-water canner or deep pot with a rack", "Jar funnel and lifter", "Bottled lemon juice or citric acid (for acidified foods)", "Timer"],
            safety: [
                "High-acid only (pH 4.6 or below): fruits, pickles with a tested vinegar brine, and acidified tomatoes. Never plain vegetables, meats, or thickened sauces.",
                "Tomatoes and tomatillos are borderline-acid — they must be acidified even though they taste acidic.",
                "Never thicken a sauce with flour or rice before canning; heat can't penetrate a thickened product.",
                "Discard any jar with a failed seal, off smell, or mold — scrape-and-taste is not safe with canned low-acid food.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }

    // MARK: - Fermentation

    /// Lacto-fermentation. `saltPercent` is by weight of the vegetables (dry
    /// salting) or of the water (brine) — the caller names which in `saltNote`.
    static func ferment(
        _ plant: String,
        prep: String,
        saltPercent: Double,
        saltNote: String,
        brine: Bool = false,
        days: String = "5–10 days at 65–72 °F",
        finish: String,
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .easy,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        let saltGrams = Int((saltPercent * 10).rounded())  // g per 100 g
        var steps = [
            "Weigh the prepped vegetables before salting — fermentation salt is a percentage of weight, not a scoop.",
            prep,
            """
            Mix in \(String(format: "%.1f", saltPercent))% salt by weight (\(saltGrams) g per 100 g of \(brine ? "water" : "vegetable")). \
            \(saltNote) Use pickling or canning salt; iodized table salt and anything with anti-caking agents makes the brine cloudy and the texture soft.
            """,
        ]

        if brine {
            steps.append("Stir until the salt dissolves, then pour the brine over the vegetables so they are completely covered.")
        } else {
            steps.append("Massage or stamp the salt in for 5–10 minutes until the vegetables release their own liquid and shrink by about a quarter.")
        }

        steps.append(contentsOf: extraSteps)
        steps.append(
            """
            Pack everything under the liquid with a weight, a fermentation plate, or a small ziplock pushed \
            down inside the jar. Any vegetable floating above the brine is where mold starts.
            """
        )
        steps.append("Loosely cap or use an airlock, and burp the jar daily if capped — fermentation builds gas.")
        steps.append("Ferment at 65–72 °F out of direct sun. Above 75 °F it goes soft and sour fast; below 60 °F it stalls.")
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
            equipment: ["Wide-mouth jar or crock", "Fermentation weights (or a cabbage leaf + small jar)", "Scale", "Airlock optional"],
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
        steps.append("Pack jars with aromatics, fill with boiling brine leaving \(headspace) of headspace, and remove air bubbles with a chopstick.")

        if let processMinutes {
            steps.append(
                """
                Process in a boiling-water canner for \(processMinutes) minutes, timing from a rolling boil and \
                adding time for altitude (+5 min at 1,001–3,000 ft, +10 at 3,001–6,000, +15 at 6,001–8,000, +20 at 8,001–10,000).
                """
            )
            steps.append("Cool undisturbed 12–24 hours, check seals, label, and store. For crisp pickles, wait 2–3 weeks before opening — the garlic and dill need the time.")
        } else {
            steps.append("Cool to room temperature, cap, and refrigerate. These keep for months cold but are not shelf-stable.")
            steps.append("Eat after 3–5 days once the brine has clouded and the flavor has mellowed.")
        }

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .vinegarPickling),
            plantName: plant,
            technique: .vinegarPickling,
            title: "Pickle \(plant.lowercased())",
            summary: "Vinegar below pH 4.6 makes even low-acid vegetables safe to store — the acid does the work heat can't.",
            steps: steps,
            shelfLife: processMinutes == nil ? "Months refrigerated" : "At least 3 months in the pantry; best within a year",
            storage: processMinutes == nil
                ? "Refrigerator door or shelf, always cold."
                : "Cool, dark pantry. Refrigerate opened jars.",
            equipment: ["Non-reactive jar (glass, not aluminum)", "Pickling or canning salt", "5% acidity vinegar", "Boiling-water canner (for shelf-stable jars)"],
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

    // MARK: - Dehydrating

    /// Dry at a temperature that removes water without cooking the crop.
    static func dehydrate(
        _ plant: String,
        prep: String,
        tempF: Int,
        hours: String,
        done: String,
        blanchFirst: String? = nil,
        shelfLife: String = "6–12 months in airtight jars",
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .moderate,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        var steps = [
            "Wash and dry the crop completely; any surface water stretches drying time and invites mold.",
            prep,
        ]
        if let blanchFirst { steps.append(blanchFirst) }
        steps.append(contentsOf: extraSteps)
        steps.append("Arrange in a single layer on trays with air circling every piece — overlapping pieces dry at different rates and the slow ones mold.")
        steps.append("Set the dehydrator to \(tempF) °F and dry for roughly \(hours), rotating trays halfway through if your unit has uneven airflow.")
        steps.append("Done when: \(done)")
        steps.append("Cool the dried food to room temperature before packing — warm food sweats in the jar and that condensation is mold.")
        steps.append("Pack in airtight jars or vacuum bags with a food-safe desiccant or oxygen absorber, store dark and cool, and shake the jar weekly for the first week to check for moisture.")

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .dehydrating),
            plantName: plant,
            technique: .dehydrating,
            title: "Dehydrate \(plant.lowercased())",
            summary: "Removes the water microbes need. Low and slow beats hot and fast — hot sets flavor and seals moisture inside.",
            steps: steps,
            shelfLife: shelfLife,
            storage: "Cool, dark, dry. Airtight with an absorber; label with the date and rehydrate or freeze anything that shows condensation.",
            equipment: ["Dehydrator with an adjustable thermostat", "Trimming knife", "Airtight jars or vacuum bags", "Food-safe desiccant / oxygen absorbers"],
            safety: [
                "Drying is not canning. Dried vegetables are not shelf-stable for years — rehydrate and cook them, or keep them cold.",
                "Never dry-can raw vegetables in a canner; there is no tested process and it is an unsafe practice.",
                "If any piece is damp, cool in the middle, or shows mold, discard the batch — mycotoxins aren't removed by rewarming.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }

    // MARK: - Curing & dry storage

    /// Cure a crop (hardens skin, seals field wounds) then store it dry.
    static func cure(
        _ plant: String,
        prep: String,
        cureSteps: [String],
        storageTemp: String,
        humidity: String,
        shelfLife: String,
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .easy,
        notes: [String] = []
    ) -> PreservationMethod {
        let steps = [
            "Harvest before the vines or tops die back completely — a healthy neck and skin are what make long storage possible.",
            prep,
        ] + cureSteps + [
            "Store at \(storageTemp) with \(humidity) humidity, in the dark with air moving around every bulb, fruit, or root.",
            "Inspect the storage every two weeks and pull any item that softens, sprouts, or molds — one bad bulb spreads fast through a bin.",
        ]

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .curing),
            plantName: plant,
            technique: .curing,
            title: "Cure and store \(plant.lowercased())",
            summary: "Curing seals field wounds and hardens the outer skin, which is the difference between a crop that lasts to spring and one that rots by November.",
            steps: steps,
            shelfLife: shelfLife,
            storage: "\(storageTemp), \(humidity) humidity, dark and ventilated — mesh, slatted shelves, or a cellar. Never plastic bags.",
            equipment: ["Shaded, airy curing space", "Mesh or slatted shelving", "A thermometer and hygrometer", "Labels"],
            safety: [
                "Discard anything with rot, soft spots, or an off smell; do not cut around mold on soft vegetables and keep the rest.",
                "Green or sprouted potatoes contain solanine — trim sprouts and green shreds deeply, and toss any that are soft or heavily greened.",
                "Onions and potatoes should never be stored together: the onion accelerates sprouting in potatoes and both pick up off-flavors.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }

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
            equipment: ["Crisper drawer, cellar, or unheated space", "Perforated bags or crates", "Thermometer and hygrometer"],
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
            steps.append("Cool undisturbed 12–24 hours, check seals, label, and store. Let jams set fully before opening — usually a day.")
        } else {
            steps.append("Ladle into freezer-safe containers leaving 1/2 inch headspace for expansion, label, and freeze. Refrigerator jams keep a month; frozen keep a year.")
        }

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .sugarPreserving),
            plantName: plant,
            technique: .sugarPreserving,
            title: processMinutes == nil ? "Freezer jam from \(plant.lowercased())" : "Make \(plant.lowercased()) jam or jelly",
            summary: "Sugar binds water so microbes can't use it, and acid plus heat finish the job. Follow a tested ratio — sugar is part of the preservation, not just the sweetness.",
            steps: steps,
            shelfLife: processMinutes == nil ? "A year frozen; a month refrigerated" : "12–18 months in the pantry",
            storage: processMinutes == nil ? "Freezer at 0 °F, or the fridge for what you'll use soon."
                : "Cool, dark pantry. Refrigerate after opening.",
            equipment: ["Wide heavy pot (jelly-cake pan for jelly)", "Jar funnel and lifter", "Thermometer or candy thermometer", "Boiling-water canner (for pantry jams)"],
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
        steps.append("Strain through cheesecloth, squeeze well, funnel into a clean bottle, and label with the crop and the date.")
        steps.append("Store in a cool, dark place. Flavored vinegars keep for a year or more; the vinegar is the preservative.")

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .infusedVinegar),
            plantName: plant,
            technique: .infusedVinegar,
            title: "Infuse vinegar with \(plant.lowercased())",
            summary: "Vinegar's acidity preserves whatever you steep in it, so this is one of the few flavorings that's genuinely shelf-stable.",
            steps: steps,
            shelfLife: "A year or more",
            storage: "Cool and dark, in a glass bottle or jar. No refrigeration needed.",
            equipment: ["Glass jar with a non-metal lid", "5% acidity vinegar", "Cheesecloth or fine strainer", "Labels"],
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
            equipment: ["Clean glass jar", "Cheesecloth", "Ice-cube tray (for freezing)", "Refrigerator thermometer if you're tracking temps"],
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
        prep: String,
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
            steps.append("Pour off the floaters and mold, rinse the good seed thoroughly in a strainer, and spread it thin on a screen or coffee filter to dry.")
        }
        steps.append(contentsOf: extraSteps)

        steps.append(drying)
        steps.append("Test a few seeds by pressing them: if they snap rather than bend, they're dry enough to store. Bendy seed will mold in the jar.")
        steps.append("Label with the variety and the date, then store in an airtight container — a jar with a silica pack, in the fridge or a cool dark cupboard.")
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
            equipment: ["Paper envelopes or paper bags (never plastic)", "Screens or coffee filters for drying", "Airtight jar", "Silica gel or uncooked rice for desiccant", "Labels"],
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

    // MARK: - Air-drying (flowers & herbs)

    static func airDry(
        _ plant: String,
        prep: String,
        method: String,
        shelfLife: String = "6–12 months kept dry and dark",
        yieldNote: String? = nil,
        season: String? = nil,
        effort: PreservationEffort = .easy,
        extraSteps: [String] = [],
        notes: [String] = []
    ) -> PreservationMethod {
        var steps = [
            "Cut in mid-morning after the dew has cleared but before the heat of the day — stems are hydrated but the flowers are dry.",
            prep,
            method,
        ]
        steps.append(contentsOf: extraSteps)
        steps.append("Keep the drying space dark, warm, dry, and airy. Light fades color; humidity molds it.")
        steps.append("When fully dry, store in a sealed box or jar with a desiccant, out of direct sun, and handle as little as possible.")

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .airDrying),
            plantName: plant,
            technique: .airDrying,
            title: "Air-dry \(plant.lowercased())",
            summary: "The oldest preservation there is: move air past the plant material and wait. Best for flowers, teas, and potpourri.",
            steps: steps,
            shelfLife: shelfLife,
            storage: "Sealed, dark, dry. Dusting and crushing are what end dried flowers — store them whole.",
            equipment: ["Twine or hangers for bundles", "A dark, airy, dry space", "Screens or mesh for flat drying", "Sealed storage box"],
            safety: [
                "Only dry plant material you're certain is edible or safe to handle — some flowers are toxic and some people are sensitized by contact.",
                "Anything that smells musty or shows mold was dried too slowly; compost it rather than storing it.",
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
            equipment: ["Garden fork or two pitchforks", "Sharp knife for tough clumps", "Hoe or trowel", "Water for deep soaker-in"],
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
