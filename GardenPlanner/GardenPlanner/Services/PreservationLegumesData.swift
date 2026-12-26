import Foundation

/// Curated preservation methods for legumes, keyed by the exact
/// common names in `plants.json`. Entries are built by `PreservationRecipe`
/// factories. Merged into the catalog by `PreservationLibrary` (union by
/// technique, so crops keyed in more than one table keep every distinct
/// method from either side).
enum PreservationLegumesData {
    static let entries: [String: [PreservationMethod]] = [
        "Green Beans (Bush)": [
            PreservationRecipe.freeze(
                "Green Beans (Bush)", prep: "Trim and cut to the length you cook with, or leave whole.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag. About 1 pound per bag is a good family portion.",
                yieldNote: "About 8 pints canned, or 8–10 bags frozen, from 10 lb",
                season: "Mid-summer",
                notes: [
                    "Frozen green beans are the single most reliable freezer crop — blanch 3 minutes and they're perfect for months.",
                ]
            ),
            PreservationRecipe.pressureCan(
                "Green Beans (Bush)",
                prep: "Wash and trim. Pack raw into hot jars, or cover with boiling water and process as hot pack.",
                pack: "Fill pint jars with beans, then cover with boiling water leaving 1 inch of headspace.",
                pintMinutes: 20, quartMinutes: 25,
                yieldNote: "About 8 pints from 10 lb",
                season: "Mid-summer", effort: .project,
                notes: [
                    "Beans must be pressure-canned — a water bath is not safe for them at any altitude.",
                    "Add 1/2 teaspoon salt per jar if you like, though salt is optional in canning.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Green Beans (Bush)", prep: "Trim and cut, or leave whole.",
                tempF: 125, hours: "8–12 hours",
                done: "the beans are brittle enough to snap",
                blanchFirst: "Blanch 3 minutes first; dried beans that skipped blanching darken and rehydrate slowly.",
                yieldNote: "About 1 cup dried from 2 lb fresh",
                season: "Mid-summer",
                notes: ["Rehydrate dried beans in warm water 30–60 minutes before cooking."]
            ),
        ],
        "Green Beans (Pole)": [
            PreservationRecipe.freeze(
                "Green Beans (Pole)",
                prep: "Trim and cut. Pole beans get thick early — slice those thinner so they blanch evenly.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag in meal-size portions.",
                season: "Mid-summer",
                notes: ["Pick pole beans daily; one overgrown pod means three more the next day."]
            ),
            PreservationRecipe.pressureCan(
                "Green Beans (Pole)", prep: "Trim and pack into jars with boiling water over them.",
                pack: "Leave 1 inch of headspace and wipe rims clean.",
                pintMinutes: 20, quartMinutes: 25,
                season: "Mid-summer", effort: .project,
                notes: ["Pressure can only — same rules and same times as bush beans."]
            ),
        ],
        "Lima Beans": [
            PreservationRecipe.freeze(
                "Lima Beans", prep: "Shell and sort by size so they blanch together.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag.",
                yieldNote: "About 3 cups shelled per pound of pods",
                season: "Late summer",
                notes: [
                    "Lima beans freeze well but lose some sweetness — blanch the full 3 minutes even for small beans.",
                ]
            ),
            PreservationRecipe.pressureCan(
                "Lima Beans", prep: "Shell and pack into jars, covering with boiling water.",
                pack: "Leave 1 inch of headspace.",
                pintMinutes: 40, quartMinutes: 50,
                season: "Late summer", effort: .project,
                notes: [
                    "Lima beans are dense and low-acid — 40 minutes for pints is the tested minimum, not a suggestion.",
                    "Never water-bath lima beans at any time or altitude.",
                ]
            ),
        ],
        "Peas (Green/Snap)": [
            PreservationRecipe.freeze(
                "Peas (Green/Snap)",
                prep: "Shell immediately after picking — pea sugar turns to starch within hours in the pod.",
                blanchMinutes: 2,
                pack: "Chill, drain, and bag. Peas freeze exceptionally well.",
                yieldNote: "About 1 cup shelled peas per 1/2 lb of pods",
                season: "Late spring",
                notes: [
                    "If you can't get them frozen within a few hours, shell and freeze them raw in a single layer — a quick blanch is still better than nothing.",
                ]
            ),
            PreservationRecipe.pressureCan(
                "Peas (Green/Snap)", prep: "Shell and pack hot into jars with boiling water over them.",
                pack: "Leave 1 inch of headspace.",
                pintMinutes: 40, quartMinutes: 40,
                season: "Late spring", effort: .project,
                notes: ["Peas are low-acid and dense — pressure canning only."]
            ),
        ],
        "Snow Peas": [
            PreservationRecipe.freeze(
                "Snow Peas", prep: "Trim the strings and leave the pods whole.",
                blanchMinutes: 2,
                pack: "Chill, drain, and bag.",
                season: "Late spring",
                notes: ["Snow peas freeze well but lose crunch — use frozen ones cooked, not in salads."]
            ),
        ],
        "Runner Beans": [
            PreservationRecipe.freeze(
                "Runner Beans", prep: "Trim and cut into portions.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag.",
                season: "Mid-summer",
                notes: ["Runner beans treat the same as green beans for every preservation method."]
            ),
            PreservationRecipe.pressureCan(
                "Runner Beans", prep: "Trim and pack into jars with boiling water.",
                pack: "Leave 1 inch of headspace.",
                pintMinutes: 20, quartMinutes: 25,
                season: "Mid-summer", effort: .project,
                notes: ["Pressure can only."]
            ),
        ],
        "Fava Beans": [
            PreservationRecipe.freeze(
                "Fava Beans",
                prep: "Shell, then blanch 2 minutes and slip off the tough outer skins — double-shelling is what makes fava beans tender.",
                blanchMinutes: 3,
                pack: "Chill, drain, and bag the shelled, skinned beans.",
                season: "Late spring",
                effort: .moderate,
                notes: [
                    "Fava beans are one of the few crops worth the double-shell labor — the skins are chewy and bitter.",
                ]
            ),
        ],
        "Soybeans": [
            PreservationRecipe.freeze(
                "Soybeans", prep: "Shell while fresh and sort by size.",
                blanchMinutes: 5,
                pack: "Chill, drain, and bag. Edamame freezes beautifully in the pod or shelled.",
                yieldNote: "About 1 cup shelled beans per 1 lb of pods",
                season: "Late summer",
                notes: ["Freeze in the pod for easy steaming later, or shelled for stir-fries and edamame dips."]
            ),
            PreservationRecipe.ferment(
                "Soybeans",
                prep: "Cook fully, then mix with a 2% salt brine and a starter culture or previous batch liquid.",
                saltPercent: 2.0, saltNote: "Dissolved in water that covers the beans.",
                brine: true, days: "3–5 days at 68–75 °F until sticky and frothy",
                finish: "Drain the sticky liquid, toss the beans with salt, and ferment 2–3 more days — that's traditional cheonggukjang or nata-style beans. Refrigerate after.",
                season: "Fall", effort: .project,
                notes: [
                    "Fermented soy is a real technique but it's a bigger project than the others on this list — start with a small batch and a trusted starter.",
                ]
            ),
        ],
    ]
}
