import Foundation

/// Curated preservation methods for brassicas, keyed by the exact
/// common names in `plants.json`. Entries are built by `PreservationRecipe`
/// factories so safety-critical numbers (canner pressures, blanch minutes,
/// salt percentages) come from one place. Merged into the catalog by
/// `PreservationLibrary`; see `PreservationLibraryData`'s predecessor
/// header in git history for the sourcing notes (USDA / NCHFP guidance).
enum PreservationBrassicasData {
    // MARK: - Brassicas

    static let entries: [String: [PreservationMethod]] = [
        "Broccoli": [
            PreservationRecipe.freeze(
                "Broccoli",
                prep: "Cut into 1 1/2-inch florets and peel the tough lower stems. Wash well — grit hides in the crowns.",
                blanchMinutes: 3,
                pack: "Blanch 3 minutes (or steam 5), chill in ice water, drain, and pack into freezer bags.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 4 cups florets per large head.",
                season: "Spring and fall",
                notes: [
                    "Under-blanching is worse than skipping blanching — enzymes keep working and the color and flavor go.",
                ]
            ),
            PreservationRecipe.ferment(
                "Broccoli",
                prep: "Cut into small florets and pack loosely into a jar with sliced carrot or a seasoned leaf.",
                saltPercent: 2.0,
                saltNote: " Use a 2–3% brine (20–30 g salt per liter of water) poured over the florets.",
                brine: true, days: "5–7 days at 65–72 °F",
                finish: "Taste at day 5; when tangy, cap and refrigerate.",
                season: "Spring and fall",
                notes: ["Fermented broccoli stays crisp if you keep it cold after fermentation."]
            ),
        ],

        "Cabbage": [
            PreservationRecipe.ferment(
                "Cabbage",
                prep: "Core and shred the cabbage thin — a mandoline or sharp knife. Whole leaves can be set aside for wraps.",
                saltPercent: 2.0,
                saltNote: " Weigh the shredded cabbage, then mix in 2% salt by weight (20 g per kilogram, about 1 level tablespoon per 5 lb). Massage or stamp it for 5–10 minutes until liquid runs.",
                brine: false, days: "3–5 weeks at 70–75 °F",
                finish: "Taste from week 2. When it's sour enough, cap and move to the fridge — cold holds the flavor where you want it.",
                yieldNote: "A 5 lb head yields about 2 quarts of sauerkraut.",
                season: "Fall and winter cabbage stores best for kraut",
                effort: .moderate,
                extraSteps: [
                    "Press the cabbage down repeatedly so it stays under its own liquid — that liquid is the brine.",
                    "Skim any foam off the top during the first week.",
                ],
                notes: [
                    "Use canning or pickling salt. Iodized table salt and anti-caking additives make the kraut soft and cloudy.",
                    "Keep everything submerged. Exposed cabbage is where mold starts.",
                    "Surface mold can be skimmed if what's below is still firm and smells clean; if it's soft or smells like rot, compost it.",
                ]
            ),
            PreservationRecipe.freeze(
                "Cabbage", prep: "Core and shred or cut into wedges. Blanching is quick because the leaves are thin.",
                blanchMinutes: 2,
                pack: "Blanch, chill, drain well, and pack into bags with the air pressed out.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen cabbage is for cooked dishes — coleslaw loses its crunch."]
            ),
            PreservationRecipe.cure(
                "Cabbage",
                prep: "Cut heads tight and free of damage; trim outer leaves but leave some wrapper protection.",
                cureSteps: [
                    "There's no real curing step for cabbage — the goal is cold, fast storage. Get it to storage temperature within a day of harvest.",
                ],
                storageTemp: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–4 months in cold storage",
                season: "Fall harvest",
                notes: [
                    "Storage cabbage wants high humidity and near-freezing. A root cellar, cold frame, or fridge crisper all work.",
                ]
            ),
        ],

        "Savoy Cabbage": [
            PreservationRecipe.ferment(
                "Savoy Cabbage",
                prep: "Core and shred. The crinkled leaves hold brine well and ferment unusually crisp.",
                saltPercent: 2.0,
                saltNote: " Mix 2% salt by weight into the shredded cabbage (20 g per kilogram) and massage until it releases liquid.",
                brine: false, days: "3–4 weeks at 70–75 °F",
                finish: "Taste from week 2; refrigerate once it's sour enough for you.",
                season: "Fall",
                notes: ["Savoy keeps its crunch better than smooth cabbage in kraut."]
            ),
            PreservationRecipe.cure(
                "Savoy Cabbage", prep: "Harvest tight heads and store whole.",
                cureSteps: ["No curing needed — move straight to cold, humid storage."],
                storageTemp: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–3 months",
                season: "Fall",
                notes: ["Savoy's loose leaves dry out fast — keep humidity high or wrap the heads."]
            ),
        ],

        "Cauliflower": [
            PreservationRecipe.freeze(
                "Cauliflower",
                prep: "Separate into 1-inch florets and peel the stem. Soak in salted water briefly to drive out anything hiding in the curd.",
                blanchMinutes: 3,
                pack: "Blanch 3 minutes in salted water (about 4 teaspoons salt per gallon), chill in ice water, drain, and bag.",
                shelfLife: "8–10 months at 0 °F",
                season: "Spring and fall",
                notes: ["Cauliflower holds up better than broccoli in the freezer but still softens — use it cooked."]
            ),
        ],

        "Brussels Sprouts": [
            PreservationRecipe.freeze(
                "Brussels Sprouts",
                prep: "Trim the stems and remove the loose outer leaves. Halve large ones so they heat through.",
                blanchMinutes: 5,
                pack: "Blanch small heads 3 minutes, medium 4, large 5 — then chill, drain, and bag.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 4 cups per pound.",
                season: "Late fall after first frost — frost sweetens them",
                notes: ["Frost genuinely improves flavor; don't harvest before a hard freeze if you can wait."]
            ),
            PreservationRecipe.ferment(
                "Brussels Sprouts", prep: "Trim and leave whole or halve. Pack into a jar.",
                saltPercent: 2.0,
                saltNote: " Cover with a 2–3% brine (20–30 g salt per liter).",
                brine: true, days: "5–7 days at 65–72 °F",
                finish: "Taste at day 5 and refrigerate when tangy.",
                season: "Fall",
                notes: ["Fermented sprouts are strong — start with a small jar."]
            ),
        ],

        "Kale": [
            PreservationRecipe.freeze(
                "Kale", prep: "Strip the leaves from the tough stems, wash well, and spin or pat dry.",
                blanchMinutes: 2,
                pack: "Blanch 2 minutes, chill, drain, and squeeze out excess water before bagging.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "A bunch yields about 4 cups packed.",
                season: "Fall and winter — frost sweetens kale",
                notes: ["Kale frozen this way goes straight into soups, stews, and sautés."]
            ),
            PreservationRecipe.dehydrate(
                "Kale", prep: "Strip leaves from stems, wash, and dry thoroughly. Leave whole or tear into chips.",
                tempF: 115, hours: "4–8 hours",
                done: "the leaves are crisp and crumble between your fingers",
                shelfLife: "6–12 months in an airtight jar",
                season: "Any time",
                extraSteps: ["Toss the dried chips with a little oil and salt after drying for a snack."],
                notes: ["Kale chips are best made fresh, but dried kale keeps for soups and powders."]
            ),
        ],

        "Collards": [
            PreservationRecipe.freeze(
                "Collards", prep: "Remove the tough midribs, chop the leaves, and wash well.",
                blanchMinutes: 3,
                pack: "Blanch 3 minutes, chill, drain, and bag.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall and winter",
                notes: ["Collards freeze better than most greens and hold flavor through winter."]
            ),
        ],

        "Mustard Greens": [
            PreservationRecipe.freeze(
                "Mustard Greens", prep: "Remove tough stems, chop, and wash well — they hold grit.",
                blanchMinutes: 2,
                pack: "Blanch 2 minutes, chill, drain, and bag.",
                shelfLife: "8–10 months at 0 °F",
                season: "Fall and spring",
                notes: ["Freezing tames the raw heat; cooked frozen greens stay punchy."]
            ),
            PreservationRecipe.ferment(
                "Mustard Greens", prep: "Chop and pack into a jar with a little ginger or chili.",
                saltPercent: 2.0,
                saltNote: " Massage 2% salt by weight into the chopped greens until they release liquid, or cover with 2–3% brine.",
                brine: false, days: "4–7 days at 65–72 °F",
                finish: "Taste at day 4; refrigerate when tangy.",
                season: "Fall",
                notes: ["Fermented mustard greens keep their heat and add sour — good in soups."]
            ),
        ],

        "Kohlrabi": [
            PreservationRecipe.freeze(
                "Kohlrabi", prep: "Peel the tough outer skin (it's woody) and cube or slice.",
                blanchMinutes: 1,
                pack: "Blanch cubes 1 minute (whole small bulbs 3), chill, drain, and bag.",
                shelfLife: "8–10 months at 0 °F",
                season: "Spring and fall",
                notes: ["Kohlrabi loses its raw crunch when frozen — use it cooked."]
            ),
            PreservationRecipe.ferment(
                "Kohlrabi", prep: "Peel and slice into coins or sticks.",
                saltPercent: 2.0,
                saltNote: " Cover with 2–3% brine.",
                brine: true, days: "5–7 days at 65–72 °F",
                finish: "Taste at day 5 and refrigerate.",
                season: "Fall",
                notes: ["Fermented kohlrabi is crisp and mildly mustardy — good in slaws."]
            ),
        ],

        "Bok Choy": [
            PreservationRecipe.freeze(
                "Bok Choy", prep: "Separate the leaves from the stems, wash well, and drain.",
                blanchMinutes: 2,
                pack: "Blanch 2 minutes, chill, drain, and bag. The stems and leaves freeze together fine.",
                shelfLife: "8–10 months at 0 °F",
                season: "Spring and fall",
                notes: ["Frozen bok choy is for stir-fries and soups — it won't stay crisp."]
            ),
        ],

        "Gai Lan (Chinese Broccoli)": [
            PreservationRecipe.freeze(
                "Gai Lan (Chinese Broccoli)",
                prep: "Trim the stems and peel any tough strings, then separate into florets and leaves.",
                blanchMinutes: 2,
                pack: "Blanch 2 minutes, chill, drain, and bag.",
                shelfLife: "8–10 months at 0 °F",
                season: "Fall and spring",
                notes: ["Blanching keeps the bright green color that makes gai lan worth eating."]
            ),
        ],

        "Chinese Cabbage (Napa)": [
            PreservationRecipe.ferment(
                "Chinese Cabbage (Napa)",
                prep: "Cut heads in half or into wedges, or shred for kimchi. Salt draws a lot of water out of napa cabbage.",
                saltPercent: 2.5,
                saltNote: " Kimchi-style: dissolve 2–3% salt by weight of the cabbage in water, submerge the cabbage, and weigh it down for 4–6 hours before rinsing.",
                brine: true, days: "1–2 days rinse, then 5–7 days with seasoning at 65–72 °F",
                finish: "Rinse, drain, mix with your seasoning paste, pack into a jar pressing out air, and ferment 5–7 days before refrigerating.",
                yieldNote: "A large head yields about 2 quarts of kimchi.",
                season: "Fall",
                effort: .moderate,
                notes: [
                    "Napa cabbage wilts fast in salt — keep a weight on it so it stays submerged.",
                    "Kimchi keeps fermenting in the fridge for months; the flavor deepens.",
                ]
            ),
            PreservationRecipe.cure(
                "Chinese Cabbage (Napa)", prep: "Harvest firm heads and store whole.",
                cureSteps: ["Move to cold storage within a day — napa goes soft quickly at room temperature."],
                storageTemp: "32–40 °F", humidity: "90–95%",
                shelfLife: "1–2 months",
                season: "Fall",
                notes: ["Napa doesn't store as long as smooth cabbage; plan to use it or ferment it."]
            ),
        ],
    ]
}
