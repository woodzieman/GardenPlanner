import Foundation

/// Curated preservation methods for nightshades, keyed by the exact
/// common names in `plants.json`. Entries are built by `PreservationRecipe`
/// factories so safety-critical numbers (canner pressures, blanch minutes,
/// salt percentages) come from one place. Merged into the catalog by
/// `PreservationLibrary`. Numbers follow USDA / National Center for Home
/// Food Preservation guidance; they assume a dial-gauge canner at 0–2,000
/// feet unless stated.
enum PreservationNightshadesData {
    // MARK: - Nightshades

    static let entries: [String: [PreservationMethod]] = [
        "Tomatoes": [
            PreservationRecipe.freeze(
                "Tomatoes",
                prep: "Wash, core, and leave whole for sauces or halve for slicing. No blanch needed — dip each tomato in boiling water for 30 seconds and into ice water only if you want the skins off.",
                blanchMinutes: nil,
                pack: "Spread whole or halved tomatoes on a baking sheet to freeze individually first, then bag them. Frozen in a clump they weld into one block.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 8–10 pints of whole fruit per 10 lb harvest; roughly 1 quart of sauce per 4 lb.",
                season: "Peak August–September",
                extraSteps: ["Freeze on a sheet pan first (flash freeze) so the pieces stay separate."],
                notes: [
                    "Freezer tomatoes come out soft — that's fine for sauces, soups, and stews, not for slicing raw.",
                ]
            ),
            PreservationRecipe.waterBath(
                "Tomatoes",
                prep: "Sort firm, ripe fruit. Wash and core. Choose a pack style: raw-pack whole, hot-pack in juice, or simmer down to a sauce or crush.",
                pack: "Fill hot jars with the tomatoes, add the acidifier to each jar *before* filling, then pour in the hot liquid leaving the headspace called for.",
                minutes: 45, headspace: "1/2 inch", acidified: true,
                yieldNote: "Roughly 22–24 pints from 35 lb of tomatoes; about 1 quart of sauce per 5 lb.",
                season: "Late summer through first frost",
                effort: .project,
                extraSteps: [
                    "For sauce or crush, simmer the tomatoes first — thin sauces need simmering to a safe consistency before jarring.",
                    "Tomato paste: cook down to a thick paste, then process half-pints for 50 minutes.",
                ],
                notes: [
                    "Green tomatoes are more acidic than ripe ones and can be canned the same way, but still acidify them.",
                    "Never can tomatoes from frost-killed or wilted vines — the acid level and quality both drop.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Tomatoes",
                prep: "Slice into 1/4-inch rings or halves, or whole the very small cherry types. Blot surface moisture.",
                tempF: 135, hours: "8–16 hours",
                done: "the slices are leathery and pliable, snapping only at the edges, with no cool, moist center",
                blanchFirst: nil,
                shelfLife: "6–12 months in airtight jars with an absorber; longer frozen",
                yieldNote: "About 1 pound fresh yields roughly 1 cup dried.",
                season: "Peak season gluts",
                extraSteps: ["Line the trays with parchment so the slices don't stick."],
                notes: [
                    "Rehydrate dried tomatoes in warm water 20–30 minutes, or pulverize to a powder for finishings.",
                ]
            ),
        ],

        "Cherry Tomatoes": [
            PreservationRecipe.freeze(
                "Cherry Tomatoes", prep: "Wash, drain, and leave whole. No peeling or blanching — the skins stay on.",
                blanchMinutes: nil,
                pack: "Flash-freeze in a single layer on a baking sheet, then tip into a freezer bag. They stay loose and grab-and-go.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 4 quarts from 5 lb.",
                season: "Continuous through fall",
                notes: ["Frozen cherry tomatoes are excellent roasted straight from the freezer — no thawing."]
            ),
            PreservationRecipe.waterBath(
                "Cherry Tomatoes", prep: "Wash and leave whole. Pack whole into clean jars, stem-ends down.",
                pack: "Add the acidifier to each jar before filling, pour in boiling water or tomato juice over the tomatoes, and remove air bubbles.",
                minutes: 40, headspace: "1/2 inch", acidified: true,
                yieldNote: "About 6 pints from 5 lb.",
                season: "Midsummer through fall",
                extraSteps: [
                    "Whole cherry tomatoes pop in the jar during processing — leave the full headspace so liquid doesn't siphon.",
                ],
                notes: ["Acidify even though they taste sweet. Tomatoes sit right at the pH boundary."]
            ),
            PreservationRecipe.infusedVinegar(
                "Cherry Tomatoes",
                prep: "Sterilize a jar, pack in whole cherry tomatoes with garlic and herbs if you like (all dried or thoroughly dry).",
                steepWeeks: "2–3 weeks",
                season: "Late season",
                notes: ["Use dried or completely dry tomatoes only. Fresh, watery fruit dilutes the acid."]
            ),
        ],

        "Peppers (Bell/Chili)": [
            PreservationRecipe.freeze(
                "Peppers (Bell/Chili)",
                prep: "Wash, core, and seed. Leave whole, cut into strips, or dice. Raw pack needs no blanch — blanching turns them soft.",
                blanchMinutes: nil,
                pack: "Flash-freeze on a tray, then bag. Label with the cut so you know what's in the bag for cooking.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 8 cups sliced per 3 lb.",
                season: "Late summer through fall",
                extraSteps: ["Wear gloves when handling hot chilies — capsaicin lasts through washing."]
            ),
            PreservationRecipe.dehydrate(
                "Peppers (Bell/Chili)",
                prep: "Slice into 1/4-inch rings or strips and remove all seeds and white pith — they slow drying and turn bitter.",
                tempF: 125, hours: "6–12 hours",
                done: "the pieces are brittle and snap cleanly, with no leathery center",
                shelfLife: "1–2 years in airtight jars with an absorber",
                yieldNote: "About 10 lb fresh dries to 1 cup flakes; a bell pepper yields roughly 1/4 cup.",
                season: "Peak season",
                extraSteps: [
                    "Grind dried peppers to flakes or powder after they're fully cool.",
                    "Keep chilies separate from sweet peppers if you want to control heat.",
                ],
                notes: ["Dried chilies keep for years and rehydrate into powders, flakes, or a reconstituted pepper."]
            ),
            PreservationRecipe.waterBath(
                "Peppers (Bell/Chili)", prep: "Wash, core, seed, and cut. Pack tightly into jars.",
                pack: "Cover with a boiling brine of 1 cup vinegar (5%) and 1 cup water per quart of peppers, plus 1 teaspoon pickling salt per quart.",
                minutes: 15, headspace: "1/2 inch",
                yieldNote: "About 4 pints from 5 lb.",
                season: "Late summer",
                effort: .moderate,
                notes: [
                    "This is a pickled-pepper product: the vinegar, not the water bath, is what makes it safe. Follow a tested ratio exactly.",
                    "Plain peppers are low-acid and cannot be water-bath canned without acidulation — always pickle them.",
                ]
            ),
            PreservationRecipe.ferment(
                "Peppers (Bell/Chili)",
                prep: "Slice into strips or leave small peppers whole. Pack into a clean jar with whatever aromatics you like.",
                saltPercent: 2.0,
                saltNote: " Dissolve the salt in 2–3% brine (20–30 g per liter of water) and pour over, or dry-salt the strips and let them release their own liquid for 30 minutes before adding brine.",
                brine: true, days: "5–7 days at 65–72 °F",
                finish: "Taste at day 5. When they're tangy and crisp, cap and move to the fridge to slow the fermentation.",
                yieldNote: "A 1-quart jar holds about 2 lb of sliced peppers.",
                season: "Late summer",
                notes: ["Fermented hot peppers are hot — the fermentation doesn't tame the heat, it adds sour."]
            ),
        ],

        "Potatoes": [
            PreservationRecipe.cure(
                "Potatoes",
                prep: "Lift on a dry day after the vines die back, brush off loose soil, and don't wash — moisture is what starts rot.",
                cureSteps: [
                    "Cure in a humid, dark, warm spot (about 75–85 °F, high humidity) for 7–10 days. This heals nicks and makes the skin papery so storage rot can't get in.",
                    "After curing, move to storage and brush off the remaining soil. Discard any that bruised, cut, or softened during curing.",
                ],
                storageTemp: "45–50 °F", humidity: "85–90%",
                shelfLife: "2–4 months cured and stored properly",
                yieldNote: "A 50 lb crop needs about 6 cubic feet of storage space.",
                season: "Lift after vines die, store through winter",
                notes: [
                    "Never refrigerate storage potatoes — cold converts starch to sugar, which burns and darkens when fried.",
                    "Store them away from onions; onions make potatoes sprout early.",
                    "Light greens the tubers. Any green parts contain solanine — cut them out deeply or discard heavily greened potatoes.",
                ]
            ),
            PreservationRecipe.freeze(
                "Potatoes",
                prep: "Peel and cut to the shape you'll cook with. Potatoes must be cooked before freezing or they turn black and gritty.",
                blanchMinutes: 5,
                pack: "Pack into containers with the cooking liquid or a little water to cover, leaving 1/2 inch headspace. The liquid keeps them from discoloring.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 4 quarts from 5 lb.",
                season: "Any time",
                effort: .moderate,
                notes: [
                    "Raw frozen potatoes turn dark and sweet — always cook (or blanch fully) first.",
                    "Freezing changes texture: they're best after freezing in soups, stews, and hashes, not as standalone sides.",
                ]
            ),
        ],

        "Eggplant": [
            PreservationRecipe.freeze(
                "Eggplant",
                prep: "Slice into 1/3-inch pieces, salt lightly, and let sit 30 minutes to draw off bitterness, then rinse and pat dry.",
                blanchMinutes: 4,
                pack: "Blanch, chill, drain, and pack into bags with a little lemon juice to guard against discoloring.",
                shelfLife: "8–10 months at 0 °F",
                yieldNote: "About 4 cups sliced per medium eggplant.",
                season: "Midsummer through fall",
                notes: [
                    "Frozen eggplant goes soft when thawed — use it cooked in stews, bakes, and curries rather than grilling.",
                ]
            ),
            PreservationRecipe.dehydrate(
                "Eggplant",
                prep: "Slice into 1/4-inch pieces. Steaming or blanching first keeps them from oxidizing dark.",
                tempF: 125, hours: "8–14 hours",
                done: "the pieces are brittle and snap, with no soft or leathery center",
                blanchFirst: "Blanch the slices 4 minutes (or steam until just tender) before drying — raw eggplant dries unevenly and darkens.",
                shelfLife: "6–12 months in airtight jars",
                season: "Peak season",
                notes: ["Rehydrate in warm water for stews and baba ganoush-style dishes."]
            ),
        ],

        "Tomatillo": [
            PreservationRecipe.waterBath(
                "Tomatillo",
                prep: "Husk the tomatillos, wash off the sticky residue well (it foams), and leave whole or cut in half.",
                pack: "Pack into jars, cover with boiling water, and add the acidifier to each jar before filling.",
                minutes: 50, headspace: "1/2 inch", acidified: true,
                yieldNote: "About 6 pints from 5 lb; tomatillos shrink a lot as they cook.",
                season: "Late summer through frost",
                extraSteps: ["Pressure-canning alternative: 10 minutes at 11 psi (dial gauge) for pints and quarts."],
                notes: [
                    "Acidify them — tomatillos are borderline-acid and need the help.",
                    "They foam while cooking; skim or leave extra headspace.",
                ]
            ),
            PreservationRecipe.freeze(
                "Tomatillo", prep: "Husk, wash well, and leave whole. Trim any root ends.",
                blanchMinutes: nil,
                pack: "Flash-freeze on a tray, then bag. They keep their shape and thaw fine for salsa verde.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen tomatillos are softer — best cooked into salsa rather than used raw."]
            ),
        ],
    ]
}
