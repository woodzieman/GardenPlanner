import Foundation

/// Curated preservation methods for herbs, keyed by the exact
/// common names in `plants.json`. Entries are built by `PreservationRecipe`
/// factories. Merged into the catalog by `PreservationLibrary` (union by
/// technique, so crops keyed in more than one table keep every distinct
/// method from either side).
enum PreservationHerbsData {
    static let entries: [String: [PreservationMethod]] = [
        "Basil": [
            PreservationRecipe.dehydrate(
                "Basil", prep: "Wash, spin completely dry, and leave whole leaves or tear coarsely.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves crumble between your fingers and smell sweet, not grassy",
                shelfLife: "6–12 months as whole leaves; crush before storing",
                season: "Mid-summer",
                notes: [
                    "Keep dried basil whole and crush it only before use — ground herbs lose volatile oil fast.",
                    "Never heat basil above about 95–115 °F; higher temps drive off the flavor you're preserving.",
                ]
            ),
            PreservationRecipe.freeze(
                "Basil", prep: "Wash and dry leaves, then leave whole or chop.",
                blanchMinutes: nil,
                pack: "Two good methods: leave whole leaves in a bag of oil, or pack chopped leaves into ice-cube trays covered with olive oil or water and freeze.",
                shelfLife: "6–8 months frozen",
                season: "Mid-summer",
                notes: ["Freezing basil blackens the leaf but keeps the flavor — it's for cooked food, not garnish."]
            ),
            PreservationRecipe.infusedOil(
                "Basil", prep: "Wash and dry leaves thoroughly — any water in the oil is a botulism risk.",
                shelfNote: "Refrigerate immediately and use within 4 days, or freeze in ice-cube trays. Never store basil-in-oil at room temperature.",
                season: "Late summer",
                notes: [
                    "Garlic- and herb-in-oil is a documented botulism vehicle at room temperature. Refrigerate or freeze, always.",
                ]
            ),
            PreservationRecipe.infusedVinegar(
                "Basil", prep: "Pack a clean jar halfway with dried or freshly dried basil.",
                steepWeeks: "2–3 weeks",
                season: "Late summer",
                notes: ["Basil vinegar is best made with dried leaves — fresh material adds water and spoilage risk."]
            ),
        ],
        "Italian Parsley": [
            PreservationRecipe.dehydrate(
                "Italian Parsley", prep: "Wash, spin dry, and leave sprigs whole or strip leaves.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves crumble easily and hold a bright green color",
                season: "All season",
                notes: ["Low heat keeps parsley green; a hot dehydrator turns it brown and flat."]
            ),
            PreservationRecipe.freeze(
                "Italian Parsley", prep: "Wash, dry, and chop.",
                blanchMinutes: nil,
                pack: "Pack into ice-cube trays with water or oil and freeze; pop out cubes as needed.",
                shelfLife: "6 months frozen",
                season: "All season",
                notes: ["Frozen parsley is for cooked food — it wilts completely as a raw garnish."]
            ),
        ],
        "Cilantro (Coriander)": [
            PreservationRecipe.dehydrate(
                "Cilantro (Coriander)", prep: "Wash, dry, and keep sprigs whole.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves crumble and stay green",
                season: "Spring and fall",
                notes: [
                    "Cilantro's flavor is the most heat-sensitive of common herbs — keep the dehydrator at 95–105 °F.",
                ]
            ),
            PreservationRecipe.freeze(
                "Cilantro (Coriander)", prep: "Wash and dry, then chop or leave whole.",
                blanchMinutes: nil,
                pack: "Freeze in oil or water cubes, or bag chopped leaves whole.",
                shelfLife: "4–6 months frozen",
                season: "Spring and fall",
                notes: [
                    " cilantro turns soapy to some people when cooked — frozen cilantro is best in salsas and finished dishes.",
                ]
            ),
        ],
        "Dill": [
            PreservationRecipe.dehydrate(
                "Dill", prep: "Cut flower heads at first bloom and leaves before; dry in small bundles.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves and fronds crumble; seed heads are brown and brittle",
                season: "Mid-summer",
                notes: ["Dry dill flower heads separately — they shatter easily and make excellent pickling spice."]
            ),
            PreservationRecipe.saveSeed(
                "Dill", prep: "Nothing — let the umbels go to brown seed.",
                harvest: "Cut seed heads into paper bags when most seeds are tan and the umbels have browned. Tie the bags shut so seed doesn't scatter.",
                drying: "Hang the bags in a warm, dry, airy spot for 2–3 weeks, then thresh and winnow by tossing in a light breeze.",
                shelfLife: "2–3 years stored cool and dry",
                season: "Late summer",
                notes: [
                    "Dill crosses readily with other umbellifers — keep it 2 ft from fennel or your seed won't be true.",
                ]
            ),
            PreservationRecipe.pickle(
                "Dill", prep: "Pack clean jars with fresh dill heads and spears.",
                brine: "1 cup 5% vinegar to 1 cup water plus 2 tablespoons pickling salt per quart jar",
                processMinutes: 10,
                season: "Mid-summer",
                notes: ["Dill is the reason pickles taste like pickles — the compound in dill flower keeps them crisp."]
            ),
        ],
        "Mint": [
            PreservationRecipe.dehydrate(
                "Mint", prep: "Wash, spin dry, and leave whole leaves on the stem.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves crumble and keep a green color",
                season: "Summer",
                notes: [
                    "Mint dries well but loses potency faster than rosemary — use it within 6 months for the best flavor.",
                ]
            ),
            PreservationRecipe.freeze(
                "Mint", prep: "Wash and dry leaves.",
                blanchMinutes: nil,
                pack: "Bag whole leaves, or blend with a little water and freeze in ice-cube trays.",
                shelfLife: "6 months frozen",
                season: "Summer",
                notes: ["Frozen mint blends straight into smoothies, teas, and sauces without thawing."]
            ),
            PreservationRecipe.infusedVinegar(
                "Mint", prep: "Pack a jar loosely with fresh mint sprigs (washed and dried).",
                steepWeeks: "2 weeks",
                season: "Summer",
                notes: ["Mint vinegar is excellent on summer vegetables and lamb."]
            ),
        ],
        "Rosemary": [
            PreservationRecipe.dehydrate(
                "Rosemary", prep: "Strip leaves from woody stems, or dry whole sprigs.",
                tempF: 115, hours: "3–6 hours",
                done: "leaves snap rather than bend",
                shelfLife: "12 months as whole leaves; 6 months once crushed",
                season: "All season",
                notes: [
                    "Rosemary is a hardy woody herb and tolerates higher drying heat than tender leaves — 115 °F is fine.",
                ]
            ),
            PreservationRecipe.coldStore(
                "Rosemary", prep: "Wrap unwashed sprigs loosely in a damp paper towel.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–3 weeks",
                place: "the crisper drawer",
                notes: ["Rosemary keeps longer in the fridge than any other herb — wrap it and forget it for a month."]
            ),
        ],
        "Thyme": [
            PreservationRecipe.dehydrate(
                "Thyme", prep: "Dry whole sprigs, then strip leaves once dry.",
                tempF: 115, hours: "3–6 hours",
                done: "leaves rub off the stem easily and snap",
                shelfLife: "12 months",
                season: "All season",
                notes: ["Drying thyme on the stem keeps the oil in until you need it."]
            ),
        ],
        "Oregano": [
            PreservationRecipe.dehydrate(
                "Oregano", prep: "Dry whole sprigs and strip leaves after.",
                tempF: 115, hours: "3–6 hours",
                done: "leaves crumble and the aroma is strong",
                shelfLife: "12 months",
                season: "Mid-summer",
                notes: [
                    "Home-dried oregano beats store-bought by a wide margin — harvest at full bloom for the strongest oil.",
                ]
            ),
            PreservationRecipe.infusedVinegar(
                "Oregano", prep: "Pack a jar with dried oregano leaves.",
                steepWeeks: "2–3 weeks",
                season: "Late summer",
                notes: ["Oregano vinegar is good on grilled vegetables and bean dishes."]
            ),
        ],
        "Sage": [
            PreservationRecipe.dehydrate(
                "Sage", prep: "Dry whole leaves.",
                tempF: 95, hours: "2–4 hours",
                done: "leaves are crisp and crumble",
                season: "All season",
                notes: ["Sage's downy leaves hold flavor well when dried at low heat."]
            ),
            PreservationRecipe.freeze(
                "Sage", prep: "Wash and dry leaves; leave whole.",
                blanchMinutes: nil,
                pack: "Layer leaves between paper towels in a bag and freeze.",
                shelfLife: "6 months frozen",
                season: "All season",
                notes: ["Frozen sage leaves drop straight into browned-butter dishes."]
            ),
        ],
        "Chives": [
            PreservationRecipe.freeze(
                "Chives", prep: "Chop while fresh.",
                blanchMinutes: nil,
                pack: "Pack into ice-cube trays with a splash of water or oil and freeze.",
                shelfLife: "6 months frozen",
                season: "Spring through fall",
                notes: ["Chives are the one herb that freezes perfectly and still works as a garnish."]
            ),
            PreservationRecipe.dehydrate(
                "Chives", prep: "Slice and dry on a screen.",
                tempF: 95, hours: "2–4 hours",
                done: "rings crumble",
                season: "Spring through fall",
                notes: ["Dried chives lose color fast — store them crushed and dark."]
            ),
            PreservationRecipe.saveSeed(
                "Chives", prep: "Let flower heads turn brown and papery.",
                harvest: "Cut whole seed heads into paper bags when they turn brown.",
                drying: "Dry 2 weeks indoors, then thresh and winnow.",
                shelfLife: "1–2 years — chive seed loses viability quickly",
                season: "Summer",
                notes: ["Sow chive seed fresh; it's notoriously short-lived in storage."]
            ),
        ],
        "Borage": [
            PreservationRecipe.dehydrate(
                "Borage",
                prep: "Dry flower heads and leaves separately — flowers for tea and garnish, leaves for a savory herb blend.",
                tempF: 95, hours: "2–4 hours",
                done: "flowers keep their blue-purple color and leaves crumble",
                season: "Summer",
                notes: ["Borage flowers keep some color when dried at low heat; higher temps turn them brown."]
            ),
            PreservationRecipe.coldStore(
                "Borage", prep: "Use immediately — borage wilts within a day of picking.",
                temperature: "36–40 °F", humidity: "90–95%",
                shelfLife: "1–2 days",
                place: "the fridge, unwashed in a perforated bag",
                season: "Summer",
                notes: ["Borage is one of the fastest-wilting herbs; pick what you'll use the same day."]
            ),
        ],
        "Fennel": [
            PreservationRecipe.dehydrate(
                "Fennel", prep: "Slice the bulb thinly, or dry fronds and seed heads separately.",
                tempF: 125, hours: "6–10 hours",
                done: "slices are brittle and snap",
                season: "Fall",
                notes: ["Dried fennel fronds make a good tea; dried bulb slices go into soups and roasts."]
            ),
            PreservationRecipe.saveSeed(
                "Fennel", prep: "Let one plant bolt and go to seed.",
                harvest: "Cut whole umbels into paper bags when most seeds are brown but not shattering.",
                drying: "Hang 2–3 weeks in a dry, airy space, then thresh and winnow.",
                shelfLife: "1–2 years",
                season: "Late summer",
                notes: [
                    "Fennel crosses freely with dill and wild fennel — keep 1/4 mile or bag the umbels for true seed.",
                ]
            ),
            PreservationRecipe.ferment(
                "Fennel", prep: "Slice the bulb and mix with 2% salt by weight.",
                saltPercent: 2.0, saltNote: "Weighed against the vegetables.",
                finish: "Pack under brine, weight, ferment 5–10 days at 65–72 °F, then refrigerate.",
                season: "Fall", effort: .moderate,
                notes: ["Fermented fennel is sharp and excellent in sandwiches and with rich fish."]
            ),
        ],
        "Lavender": [
            PreservationRecipe.airDry(
                "Lavender", prep: "Strip the lower 2 inches of stems and tie into small bundles.",
                method: "Hang bundles upside down in a dark, warm, dry, airy spot for 2–3 weeks.",
                season: "Mid-summer",
                notes: [
                    "Dry lavender in the dark — sunlight bleaches the color and drives off oil.",
                    "Only use culinary-grade lavender (Lavandula angustifolia) if you intend to eat or tea it; ornamental cultivars can be high in camphor.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Lavender", prep: "Lay sprigs in a single layer.",
                tempF: 95, hours: "2–4 hours",
                done: "buds are dry and still fragrant",
                season: "Mid-summer",
                notes: ["A dehydrator at 95–105 °F dries lavender faster than hanging and keeps more oil in the bud."]
            ),
        ],
    ]
}
