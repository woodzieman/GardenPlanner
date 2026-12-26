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
                basket in, and time it from the moment the water returns to a boil — \(blanchMinutes) \(blanchMinutes ==
                    1 ? "minute" : "minutes"). \
                If the water doesn't come back to a boil within a minute, the pot is too full; blanch in smaller batches.
                """
            )
            steps.append(
                """
                Chill immediately in ice water for the same \(blanchMinutes) \(blanchMinutes == 1 ? "minute" :
                    "minutes") — \
                stopping the cooking is what keeps the color and texture. Thin leaves (spinach, herbs) need only about half that.
                """
            )
            steps.append("Drain well and pat dry; wet packs freeze into one solid block and frost over.")
        } else {
            steps
                .append(
                    "No blanch needed for this crop — blanching would turn it to mush. Work fast so it goes into the freezer while still cold."
                )
        }

        steps.append(contentsOf: extraSteps)
        steps.append(pack)
        steps
            .append(
                "Press out as much air as you can, then label with the crop and the date. An unlabeled bag of frozen something is a lost bag."
            )
        steps
            .append(
                "Freeze at 0 °F or below. Quality holds best within the shelf-life window below; it stays safe longer than that."
            )

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .freezing),
            plantName: plant,
            technique: .freezing,
            title: "Freeze \(plant.lowercased())",
            summary: "The fastest way to keep a glut, and the one that holds the most fresh flavor — if you blanch first.",
            steps: steps,
            shelfLife: shelfLife,
            storage: "Freezer at 0 °F or below. Stack bags flat so they thaw and stack evenly; don't crowd the freezer during a big harvest.",
            equipment: [
                "Freezer-safe bags or vacuum bags",
                "Pot or steamer basket",
                "Ice-water bath",
                "Marker for labels",
            ],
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
            equipment: [
                "Dial- or weighted-gauge pressure canner (never a boilerless 'percolator')",
                "Jar funnel and lid lifter",
                "Headspace ruler or magnet",
                "Timer",
            ],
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
        steps
            .append(
                "Check seals (lid center stays down and doesn't click), then wash, label with crop and date, and store without bands."
            )

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .waterBathCanning),
            plantName: plant,
            technique: .waterBathCanning,
            title: "Water-bath can \(plant.lowercased())",
            summary: "For high-acid foods only. The bath reaches 212 °F, which is enough for acid and mold — not for botulism spores.",
            steps: steps,
            shelfLife: "12–18 months for best quality",
            storage: "Cool (50–70 °F), dark, dry, with air around the jars.",
            equipment: [
                "Boiling-water canner or deep pot with a rack",
                "Jar funnel and lifter",
                "Bottled lemon juice or citric acid (for acidified foods)",
                "Timer",
            ],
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
}
