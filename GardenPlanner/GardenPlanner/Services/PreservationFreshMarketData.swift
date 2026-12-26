import Foundation

/// Curated preservation methods for fresh-market vegetables, keyed by the exact
/// common names in `plants.json`. Entries are built by `PreservationRecipe`
/// factories. Merged into the catalog by `PreservationLibrary` (union by
/// technique, so crops keyed in more than one table keep every distinct
/// method from either side).
enum PreservationFreshMarketData {
    static let entries: [String: [PreservationMethod]] = [
        "Sweet Corn": [
            PreservationRecipe.freeze(
                "Sweet Corn",
                prep: "Husk and silk. Corn sugar turns to starch within hours of picking — get it cold fast.",
                blanchMinutes: 9,
                pack: "Blanch whole ears 9 minutes (medium), chill, then cut kernels off for whole-kernel freezes or leave whole ears.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 4 cups kernels per dozen ears",
                season: "Mid to late summer",
                notes: [
                    "Blanch whole ears before cutting — NCHFP's 9-minute time is for the ear, and kernels cut first lose flavor into the water.",
                ]
            ),
            PreservationRecipe.pressureCan(
                "Sweet Corn", prep: "Blanch whole ears 7–11 minutes by size, chill, then cut kernels off the cob.",
                pack: "Pack hot kernels into jars with boiling water or hot packing liquid, leaving 1 inch of headspace.",
                pintMinutes: 55, quartMinutes: 85,
                yieldNote: "About 6 pints from 12 dozen ears",
                season: "Late summer", effort: .project,
                notes: [
                    "Corn is low-acid and dense — pressure canning only, at 55 minutes for pints.",
                    "Cream-style corn takes 85 minutes for pints; whole kernel takes 55.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Sweet Corn", prep: "Blanch ears, cut kernels, and spread in a single layer.",
                tempF: 125, hours: "8–12 hours",
                done: "kernels are dry and hard, not leathery",
                blanchFirst: "Blanch whole ears 7–9 minutes before cutting — raw-dried corn darkens and rehydrates poorly.",
                season: "Late summer",
                notes: ["Dried corn goes into hominy, cornmeal, or succotash — rehydrate in warm water 45–60 minutes."]
            ),
        ],
        "Popcorn": [
            PreservationRecipe.cure(
                "Popcorn", prep: "Leave ears on the stalk until the husks are brown and the kernels test hard.",
                cureSteps: [
                    "Cure harvested ears in a dry, airy, shaded spot for 2–4 weeks so kernel moisture drops to about 13–14%.",
                    "Test by popping a few kernels: they should pop loudly and fully.",
                ],
                storageTemp: "50–70 °F", humidity: "50–60%",
                shelfLife: "1–2 years when kept dry",
                season: "Fall",
                notes: ["Popcorn at the wrong moisture won't pop — too dry and it burns, too wet and it chewy."]
            ),
            PreservationRecipe.saveSeed(
                "Popcorn", prep: "Select ears from the best plants.",
                harvest: "Hang dry-cured ears in a cool, dry, airy spot through winter.",
                drying: "Shell and store in airtight containers with a desiccant.",
                shelfLife: "3–5 years if kept cool and dry",
                season: "Fall",
                notes: [
                    "Isolate popcorn from other corn by 100+ ft or bag the ears — corn cross-pollinates freely and your popcorn will not come true.",
                ]
            ),
        ],
        "Asparagus": [
            PreservationRecipe.freeze(
                "Asparagus", prep: "Snap off woody ends and cut into even lengths.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag.",
                yieldNote: "About 4 bags from 4 lb",
                season: "Spring",
                notes: [
                    "Asparagus is at its best within days of cutting — blanch and freeze the same morning for the best result.",
                ]
            ),
            PreservationRecipe.pressureCan(
                "Asparagus", prep: "Trim spears and stand them upright in jars, or pack lengthwise.",
                pack: "Pour boiling over the spears leaving 1 inch of headspace.",
                pintMinutes: 30, quartMinutes: 40,
                season: "Spring", effort: .project,
                notes: ["Asparagus is low-acid — pressure canning only. 30 minutes for pints is the tested time."]
            ),
        ],
        "Artichokes (Globe)": [
            PreservationRecipe.freeze(
                "Artichokes (Globe)",
                prep: "Trim stems, remove choke from halved heads, and rub cut surfaces with lemon to prevent browning.",
                blanchMinutes: 7,
                pack: "Chill, drain, and bag halves or whole baby artichokes.",
                season: "Late spring and fall",
                effort: .moderate,
                notes: ["Artichokes oxidize fast — lemon rub and a quick blanch keep them bright."]
            ),
            PreservationRecipe.pressureCan(
                "Artichokes (Globe)", prep: "Trim, halve, remove choke, and pack into jars.",
                pack: "Cover with boiling water leaving 1 inch of headspace; add 1 tablespoon lemon juice per pint.",
                pintMinutes: 30, quartMinutes: 40,
                season: "Late spring", effort: .project,
                notes: [
                    "Artichokes are low-acid and must be acidified with lemon juice even when pressure-canned — they're borderline and the tested process requires it.",
                ]
            ),
        ],
        "Celery": [
            PreservationRecipe.freeze(
                "Celery", prep: "Slice crosswise into 1-inch pieces.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag.",
                season: "Fall",
                notes: [
                    "Frozen celery is for cooked dishes only — it loses all crunch. Dice and freeze for soups and stews.",
                ]
            ),
            PreservationRecipe.coldStore(
                "Celery", prep: "Leave the head intact; wrap loosely in foil or a perforated bag.",
                temperature: "32–36 °F", humidity: "95–100%",
                shelfLife: "2–4 weeks",
                place: "the crisper drawer",
                notes: ["Keep celery away from apples — ethylene makes it limp and bitter."]
            ),
        ],
        "Okra": [
            PreservationRecipe.freeze(
                "Okra", prep: "Wash and trim caps; leave whole or slice into coins.",
                blanchMinutes: 4,
                pack: "Drill-freeze on a tray first, then bag — frozen okra clumps otherwise.",
                season: "Mid to late summer",
                notes: [
                    "Freezing tames the slime only if you blanch and freeze individually; cooked frozen okra is still softer than fresh.",
                ]
            ),
            PreservationRecipe.pressureCan(
                "Okra", prep: "Trim and leave whole or cut.",
                pack: "Pack into jars and cover with boiling water leaving 1 inch of headspace.",
                pintMinutes: 25, quartMinutes: 40,
                season: "Late summer", effort: .project,
                notes: [
                    "Add 1 teaspoon vinegar or 1/2 teaspoon citric acid per quart jar to help with slime; okra is low-acid so it must be pressure-canned regardless.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Okra", prep: "Slice into 1/4-inch rounds.",
                tempF: 125, hours: "8–12 hours",
                done: "slices are brittle and snap",
                blanchFirst: "Blanch 3–4 minutes; raw-dried okra is excessively slimy when rehydrated.",
                season: "Late summer",
                notes: ["Dried okra is the classic answer to slime — it thickens gumbo without the mucilage."]
            ),
        ],
        "Rhubarb": [
            PreservationRecipe.freeze(
                "Rhubarb", prep: "Remove leaves (they're toxic), chop stalks into 1-inch pieces.",
                blanchMinutes: nil,
                pack: "Bag and freeze raw, or poach briefly and freeze in syrup.",
                shelfLife: "12 months at 0 °F",
                season: "Spring",
                notes: [
                    "Rhubarb leaves contain oxalic acid and are not edible — discard them, never feed them to animals.",
                    "Rhubarb needs no blanching; its acid holds color and texture well frozen.",
                ]
            ),
            PreservationRecipe.sugarPreserve(
                "Rhubarb", prep: "Chop and cook down with a little sugar until broken.",
                ratioNote: "Rhubarb is high in acid and pectin — it jellies easily. Follow a tested ratio (usually equal weight sugar).",
                processMinutes: 10,
                season: "Spring", effort: .moderate,
                notes: ["Rhubarb jelly is excellent; rhubarb 'jam' with strawberries is a spring classic."]
            ),
            PreservationRecipe.dehydrate(
                "Rhubarb", prep: "Slice stalks into 1/4-inch pieces.",
                tempF: 125, hours: "6–10 hours",
                done: "pieces are brittle and snap",
                season: "Spring",
                notes: ["Dried rhubarb goes into powders for sauces and into crumble toppings."]
            ),
        ],
    ]
}
