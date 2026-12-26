import Foundation

/// Drying factories for `PreservationRecipe` (split out of the original
/// single file; each factory assembles the technique's general steps and
/// injects the crop's specifics, so a method reads as a complete how-to).
extension PreservationRecipe {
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
        steps
            .append(
                "Arrange in a single layer on trays with air circling every piece — overlapping pieces dry at different rates and the slow ones mold."
            )
        steps
            .append(
                "Set the dehydrator to \(tempF) °F and dry for roughly \(hours), rotating trays halfway through if your unit has uneven airflow."
            )
        steps.append("Done when: \(done)")
        steps
            .append(
                "Cool the dried food to room temperature before packing — warm food sweats in the jar and that condensation is mold."
            )
        steps
            .append(
                "Pack in airtight jars or vacuum bags with a food-safe desiccant or oxygen absorber, store dark and cool, and shake the jar weekly for the first week to check for moisture."
            )

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .dehydrating),
            plantName: plant,
            technique: .dehydrating,
            title: "Dehydrate \(plant.lowercased())",
            summary: "Removes the water microbes need. Low and slow beats hot and fast — hot sets flavor and seals moisture inside.",
            steps: steps,
            shelfLife: shelfLife,
            storage: "Cool, dark, dry. Airtight with an absorber; label with the date and rehydrate or freeze anything that shows condensation.",
            equipment: [
                "Dehydrator with an adjustable thermostat",
                "Trimming knife",
                "Airtight jars or vacuum bags",
                "Food-safe desiccant / oxygen absorbers",
            ],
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
            equipment: [
                "Shaded, airy curing space",
                "Mesh or slatted shelving",
                "A thermometer and hygrometer",
                "Labels",
            ],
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
        steps
            .append(
                "When fully dry, store in a sealed box or jar with a desiccant, out of direct sun, and handle as little as possible."
            )

        return PreservationMethod(
            id: PreservationMethod.makeID(plant: plant, technique: .airDrying),
            plantName: plant,
            technique: .airDrying,
            title: "Air-dry \(plant.lowercased())",
            summary: "The oldest preservation there is: move air past the plant material and wait. Best for flowers, teas, and potpourri.",
            steps: steps,
            shelfLife: shelfLife,
            storage: "Sealed, dark, dry. Dusting and crushing are what end dried flowers — store them whole.",
            equipment: [
                "Twine or hangers for bundles",
                "A dark, airy, dry space",
                "Screens or mesh for flat drying",
                "Sealed storage box",
            ],
            safety: [
                "Only dry plant material you're certain is edible or safe to handle — some flowers are toxic and some people are sensitized by contact.",
                "Anything that smells musty or shows mold was dried too slowly; compost it rather than storing it.",
            ] + notes,
            yieldNote: yieldNote,
            season: season,
            effort: effort
        )
    }
}
