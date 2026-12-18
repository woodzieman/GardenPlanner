import Foundation

/// Curated preservation how-tos, keyed by the exact common names in `plants.json`.
///
/// Every entry is built by a `PreservationRecipe` factory so the safety-critical
/// numbers (canner pressures, blanch minutes, salt percentages, acidification)
/// come from one place. Varieties without a curated entry fall back to their
/// `PlantCategory` set in `PreservationLibrary`, so every plant in the database
/// resolves to at least one method — see `PreservationLibraryTests`.
///
/// Numbers follow USDA / National Center for Home Food Preservation guidance.
/// They assume a dial-gauge canner at 0–2,000 feet unless stated; the recipes
/// carry the altitude adjustments inline.
enum PreservationLibraryData {

    // MARK: - Nightshades

    static let nightshades: [String: [PreservationMethod]] = [
        "Tomatoes": [
            PreservationRecipe.freeze(
                "Tomatoes", prep: "Wash, core, and leave whole for sauces or halve for slicing. No blanch needed — dip each tomato in boiling water for 30 seconds and into ice water only if you want the skins off.",
                blanchMinutes: nil,
                pack: "Spread whole or halved tomatoes on a baking sheet to freeze individually first, then bag them. Frozen in a clump they weld into one block.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 8–10 pints of whole fruit per 10 lb harvest; roughly 1 quart of sauce per 4 lb.",
                season: "Peak August–September",
                extraSteps: ["Freeze on a sheet pan first (flash freeze) so the pieces stay separate."],
                notes: ["Freezer tomatoes come out soft — that's fine for sauces, soups, and stews, not for slicing raw."]
            ),
            PreservationRecipe.waterBath(
                "Tomatoes", prep: "Sort firm, ripe fruit. Wash and core. Choose a pack style: raw-pack whole, hot-pack in juice, or simmer down to a sauce or crush.",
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
                "Tomatoes", prep: "Slice into 1/4-inch rings or halves, or whole the very small cherry types. Blot surface moisture.",
                tempF: 135, hours: "8–16 hours",
                done: "the slices are leathery and pliable, snapping only at the edges, with no cool, moist center",
                blanchFirst: nil,
                shelfLife: "6–12 months in airtight jars with an absorber; longer frozen",
                yieldNote: "About 1 pound fresh yields roughly 1 cup dried.",
                season: "Peak season gluts",
                extraSteps: ["Line the trays with parchment so the slices don't stick."],
                notes: ["Rehydrate dried tomatoes in warm water 20–30 minutes, or pulverize to a powder for finishings."]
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
                extraSteps: ["Whole cherry tomatoes pop in the jar during processing — leave the full headspace so liquid doesn't siphon."],
                notes: ["Acidify even though they taste sweet. Tomatoes sit right at the pH boundary."]
            ),
            PreservationRecipe.infusedVinegar(
                "Cherry Tomatoes", prep: "Sterilize a jar, pack in whole cherry tomatoes with garlic and herbs if you like (all dried or thoroughly dry).",
                steepWeeks: "2–3 weeks",
                season: "Late season",
                notes: ["Use dried or completely dry tomatoes only. Fresh, watery fruit dilutes the acid."]
            ),
        ],

        "Peppers (Bell/Chili)": [
            PreservationRecipe.freeze(
                "Peppers (Bell/Chili)", prep: "Wash, core, and seed. Leave whole, cut into strips, or dice. Raw pack needs no blanch — blanching turns them soft.",
                blanchMinutes: nil,
                pack: "Flash-freeze on a tray, then bag. Label with the cut so you know what's in the bag for cooking.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 8 cups sliced per 3 lb.",
                season: "Late summer through fall",
                extraSteps: ["Wear gloves when handling hot chilies — capsaicin lasts through washing."]
            ),
            PreservationRecipe.dehydrate(
                "Peppers (Bell/Chili)", prep: "Slice into 1/4-inch rings or strips and remove all seeds and white pith — they slow drying and turn bitter.",
                tempF: 125, hours: "6–12 hours",
                done: "the pieces are brittle and snap cleanly, with no leathery center",
                shelfLife: "1–2 years in airtight jars with an absorber",
                yieldNote: "About 10 lb fresh dries to 1 cup flakes; a bell pepper yields roughly 1/4 cup.",
                season: "Peak season",
                extraSteps: ["Grind dried peppers to flakes or powder after they're fully cool.", "Keep chilies separate from sweet peppers if you want to control heat."],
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
                "Peppers (Bell/Chili)", prep: "Slice into strips or leave small peppers whole. Pack into a clean jar with whatever aromatics you like.",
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
                "Potatoes", prep: "Lift on a dry day after the vines die back, brush off loose soil, and don't wash — moisture is what starts rot.",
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
                "Potatoes", prep: "Peel and cut to the shape you'll cook with. Potatoes must be cooked before freezing or they turn black and gritty.",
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
                "Eggplant", prep: "Slice into 1/3-inch pieces, salt lightly, and let sit 30 minutes to draw off bitterness, then rinse and pat dry.",
                blanchMinutes: 4,
                pack: "Blanch, chill, drain, and pack into bags with a little lemon juice to guard against discoloring.",
                shelfLife: "8–10 months at 0 °F",
                yieldNote: "About 4 cups sliced per medium eggplant.",
                season: "Midsummer through fall",
                notes: ["Frozen eggplant goes soft when thawed — use it cooked in stews, bakes, and curries rather than grilling."]
            ),
            PreservationRecipe.dehydrate(
                "Eggplant", prep: "Slice into 1/4-inch pieces. Steaming or blanching first keeps them from oxidizing dark.",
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
                "Tomatillo", prep: "Husk the tomatillos, wash off the sticky residue well (it foams), and leave whole or cut in half.",
                pack: "Pack into jars, cover with boiling water, and add the acidifier to each jar before filling.",
                minutes: 50, headspace: "1/2 inch", acidified: true,
                yieldNote: "About 6 pints from 5 lb; tomatillos shrink a lot as they cook.",
                season: "Late summer through frost",
                extraSteps: ["Pressure-canning alternative: 10 minutes at 11 psi (dial gauge) for pints and quarts."],
                notes: ["Acidify them — tomatillos are borderline-acid and need the help.", "They foam while cooking; skim or leave extra headspace."]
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

    // MARK: - Brassicas

    static let brassicas: [String: [PreservationMethod]] = [
        "Broccoli": [
            PreservationRecipe.freeze(
                "Broccoli", prep: "Cut into 1 1/2-inch florets and peel the tough lower stems. Wash well — grit hides in the crowns.",
                blanchMinutes: 3,
                pack: "Blanch 3 minutes (or steam 5), chill in ice water, drain, and pack into freezer bags.",
                shelfLife: "10–12 months at 0 °F",
                yieldNote: "About 4 cups florets per large head.",
                season: "Spring and fall",
                notes: ["Under-blanching is worse than skipping blanching — enzymes keep working and the color and flavor go."]
            ),
            PreservationRecipe.ferment(
                "Broccoli", prep: "Cut into small florets and pack loosely into a jar with sliced carrot or a seasoned leaf.",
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
                "Cabbage", prep: "Core and shred the cabbage thin — a mandoline or sharp knife. Whole leaves can be set aside for wraps.",
                saltPercent: 2.0,
                saltNote: " Weigh the shredded cabbage, then mix in 2% salt by weight (20 g per kilogram, about 1 level tablespoon per 5 lb). Massage or stamp it for 5–10 minutes until liquid runs.",
                brine: false, days: "3–5 weeks at 70–75 °F",
                finish: "Taste from week 2. When it's sour enough, cap and move to the fridge — cold holds the flavor where you want it.",
                yieldNote: "A 5 lb head yields about 2 quarts of sauerkraut.",
                season: "Fall and winter cabbage stores best for kraut",
                effort: .moderate,
                extraSteps: ["Press the cabbage down repeatedly so it stays under its own liquid — that liquid is the brine.", "Skim any foam off the top during the first week."],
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
                "Cabbage", prep: "Cut heads tight and free of damage; trim outer leaves but leave some wrapper protection.",
                cureSteps: ["There's no real curing step for cabbage — the goal is cold, fast storage. Get it to storage temperature within a day of harvest."],
                storageTemp: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–4 months in cold storage",
                season: "Fall harvest",
                notes: ["Storage cabbage wants high humidity and near-freezing. A root cellar, cold frame, or fridge crisper all work."]
            ),
        ],

        "Savoy Cabbage": [
            PreservationRecipe.ferment(
                "Savoy Cabbage", prep: "Core and shred. The crinkled leaves hold brine well and ferment unusually crisp.",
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
                "Cauliflower", prep: "Separate into 1-inch florets and peel the stem. Soak in salted water briefly to drive out anything hiding in the curd.",
                blanchMinutes: 3,
                pack: "Blanch 3 minutes in salted water (about 4 teaspoons salt per gallon), chill in ice water, drain, and bag.",
                shelfLife: "8–10 months at 0 °F",
                season: "Spring and fall",
                notes: ["Cauliflower holds up better than broccoli in the freezer but still softens — use it cooked."]
            ),
        ],

        "Brussels Sprouts": [
            PreservationRecipe.freeze(
                "Brussels Sprouts", prep: "Trim the stems and remove the loose outer leaves. Halve large ones so they heat through.",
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
                "Gai Lan (Chinese Broccoli)", prep: "Trim the stems and peel any tough strings, then separate into florets and leaves.",
                blanchMinutes: 2,
                pack: "Blanch 2 minutes, chill, drain, and bag.",
                shelfLife: "8–10 months at 0 °F",
                season: "Fall and spring",
                notes: ["Blanching keeps the bright green color that makes gai lan worth eating."]
            ),
        ],

        "Chinese Cabbage (Napa)": [
            PreservationRecipe.ferment(
                "Chinese Cabbage (Napa)", prep: "Cut heads in half or into wedges, or shred for kimchi. Salt draws a lot of water out of napa cabbage.",
                saltPercent: 2.5,
                saltNote: " Kimchi-style: dissolve 2–3% salt by weight of the cabbage in water, submerge the cabbage, and weigh it down for 4–6 hours before rinsing.",
                brine: true, days: "1–2 days rinse, then 5–7 days with seasoning at 65–72 °F",
                finish: "Rinse, drain, mix with your seasoning paste, pack into a jar pressing out air, and ferment 5–7 days before refrigerating.",
                yieldNote: "A large head yields about 2 quarts of kimchi.",
                season: "Fall",
                effort: .moderate,
                notes: ["Napa cabbage wilts fast in salt — keep a weight on it so it stays submerged.", "Kimchi keeps fermenting in the fridge for months; the flavor deepens."]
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

    // MARK: - Roots & alliums

    static let roots: [String: [PreservationMethod]] = [
        "Carrots": [
            PreservationRecipe.coldStore(
                "Carrots", prep: "Brush off loose soil — don't wash unless you're using them right away. Trim tops to 1/2 inch so they don't draw moisture out of the root.",
                temperature: "32–40 °F", humidity: "95–100%",
                shelfLife: "4–6 months",
                place: "a rooted cellar, a buried container of damp sand, or your fridge crisper in an open bag",
                yieldNote: "A 10 lb harvest stores well in a 5-gallon crate of sand.",
                season: "Fall harvest into spring",
                extraSteps: [
                    "Layer the carrots in a container with damp sand, peat, or shredded leaves so no root touches another and none is exposed.",
                    "Keep the media consistently damp but not wet — soggy media rots the crop, dry media shrivels it.",
                ],
                notes: ["Carrots that freeze and thaw turn rubbery; keep storage just above freezing.", "Carrots and apples together give the apples an off-taste — store them apart."]
            ),
            PreservationRecipe.freeze(
                "Carrots", prep: "Peel and cut to the size you'll cook with — coins, slices, or lengthwise strips.",
                blanchMinutes: 2,
                pack: "Blanch diced or sliced carrots 2 minutes (small whole carrots 5), chill, drain, and bag.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen carrots are best in soups and stews; they're softer than fresh."]
            ),
            PreservationRecipe.pressureCan(
                "Carrots", prep: "Wash, peel, and slice into 1/2-inch coins or sticks. Leave the packing liquid plain — no oil or thickeners.",
                pack: "Pack loosely into hot jars (raw pack) or fill a jar with carrots and cover with boiling water or packing liquid (hot pack), leaving the headspace.",
                pintMinutes: 25, quartMinutes: 30, headspace: "1 inch",
                yieldNote: "About 8 pints from 10 lb.",
                season: "Fall",
                notes: ["Carrots are low-acid: pressure canning only, never a water bath.", "Add 1 teaspoon lemon juice per quart of jar water if you like, though it isn't required for carrots."]
            ),
            PreservationRecipe.dehydrate(
                "Carrots", prep: "Peel and slice into 1/4-inch coins or strips. Blanch first for better color and rehydration.",
                tempF: 125, hours: "6–10 hours",
                done: "the pieces are brittle and snap cleanly",
                blanchFirst: "Blanch 2 minutes (slices) or 5 minutes (small whole), then chill and drain before drying.",
                shelfLife: "6–12 months in airtight jars",
                season: "Fall",
                notes: ["Rehydrate dried carrots in warm water 20–30 minutes for soups and stews."]
            ),
        ],

        "Beets": [
            PreservationRecipe.coldStore(
                "Beets", prep: "Twist or cut off the tops leaving 1 inch of stem (tops draw moisture), and leave the taproot intact. Don't wash until use.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "4–6 months",
                place: "damp sand or peat in a crate, a root cellar, or the fridge crisper",
                season: "Fall into spring",
                extraSteps: ["Layer in damp media so no root is exposed to air."],
                notes: ["Beets store best barely above freezing with high humidity."]
            ),
            PreservationRecipe.freeze(
                "Beets", prep: "Wash, then cook whole until tender — beets must be cooked before freezing or they turn tough and dark.",
                blanchMinutes: nil,
                pack: "After cooking, slip off the skins, slice or leave whole, and pack into containers with a little cooking liquid.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                effort: .moderate,
                extraSteps: ["Cook whole before peeling — the color stays put and the flavor is cleaner.", "Wear gloves when handling beets; the pigment stains hands and counters for days."]
            ),
            PreservationRecipe.pressureCan(
                "Beets", prep: "Wash, cook, peel, and leave whole (small) or cut into cubes or slices.",
                pack: "Pack hot into jars and cover with boiling water or packing liquid, leaving the headspace.",
                pintMinutes: 30, quartMinutes: 35, headspace: "1 inch",
                yieldNote: "About 7 pints from 8 lb.",
                season: "Fall",
                notes: ["Beets are low-acid — pressure can only. Do not water-bath them.", "Add 1 tablespoon vinegar or lemon juice per quart if you want to protect color, though it's not a safety requirement for beets alone."]
            ),
            PreservationRecipe.ferment(
                "Beets", prep: "Cook, peel, and slice into coins or wedges. Pack into a jar with sliced garlic or carrot.",
                saltPercent: 2.0,
                saltNote: " Cover with 2–3% brine.",
                brine: true, days: "5–7 days at 65–72 °F",
                finish: "Taste at day 5 and refrigerate.",
                season: "Fall",
                notes: ["Cooked beets ferment fast and color everything — use a jar you don't mind staining."]
            ),
        ],

        "Radishes": [
            PreservationRecipe.freeze(
                "Radishes", prep: "Wash and leave whole or halve. Radishes lose their crunch when frozen raw, so freeze them for cooked use.",
                blanchMinutes: nil,
                pack: "Pack into bags with a little water or use dry in soups and stews.",
                shelfLife: "8–10 months at 0 °F",
                season: "Spring and fall",
                notes: ["Frozen radishes are good in soups, not in salads — the texture never comes back."]
            ),
            PreservationRecipe.ferment(
                "Radishes", prep: "Leave whole or halve and pack into a jar with a spicy seasoning if you like.",
                saltPercent: 2.0,
                saltNote: " Cover with 2–3% brine.",
                brine: true, days: "4–6 days at 65–72 °F",
                finish: "Taste at day 4 and refrigerate.",
                season: "Spring and fall",
                notes: ["Fermented radishes are spicy, sour, and crisp — excellent quick side dish."]
            ),
            PreservationRecipe.coldStore(
                "Radishes", prep: "Twist off the tops and wash before storing — tops draw moisture from the root.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–4 weeks",
                place: "the fridge crisper in a perforated bag",
                season: "Spring and fall",
                notes: ["Radishes don't store long; pickling or fermenting is the better use for a glut."]
            ),
        ],

        "Turnips": [
            PreservationRecipe.coldStore(
                "Turnips", prep: "Remove tops and wash before storing, or brush off soil and store dry for very short term.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–4 months",
                place: "damp sand or peat in a crate, or the fridge crisper",
                season: "Fall into spring",
                notes: ["Turnips store shorter than carrots — plan to use them through winter."]
            ),
            PreservationRecipe.freeze(
                "Turnips", prep: "Peel and cube.",
                blanchMinutes: 2,
                pack: "Blanch cubes 2 minutes, chill, drain, and bag.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen turnips are best mashed or in stews."]
            ),
        ],

        "Parsnips": [
            PreservationRecipe.coldStore(
                "Parsnips", prep: "Brush off soil and remove tops. Store unwashed for longer life.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "4–6 months",
                place: "damp sand or peat, or the fridge crisper",
                season: "Fall into spring — frost sweetens them",
                notes: ["Parsnips overwinter in the ground in mild climates and sweeten after frost."]
            ),
            PreservationRecipe.freeze(
                "Parsnips", prep: "Peel and cube or slice.",
                blanchMinutes: 2,
                pack: "Blanch 2 minutes, chill, drain, and bag.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen parsnips roast and mash well."]
            ),
        ],

        "Rutabagas": [
            PreservationRecipe.coldStore(
                "Rutabagas", prep: "Remove tops and brush off soil. Wax-coated store-bought ones don't need curing; home-grown store best unwashed.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "4–6 months",
                place: "damp sand or peat, or a root cellar",
                season: "Fall into spring",
                notes: ["Rutabagas store longer than turnips and sweeten with frost."]
            ),
            PreservationRecipe.freeze(
                "Rutabagas", prep: "Peel and cube.",
                blanchMinutes: 3,
                pack: "Blanch cubes 3 minutes, chill, drain, and bag.",
                shelfLife: "10–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen rutabaga is best mashed or in soups."]
            ),
        ],

        "Sweet Potatoes": [
            PreservationRecipe.cure(
                "Sweet Potatoes", prep: "Lift on a dry day before a frost, handle gently — bruised skin rots in storage, and cure depends on intact skin.",
                cureSteps: [
                    "Cure at 80–90 °F with high humidity (85–95%) for 7–10 days. This converts starch to sugar, heals bruises, and sets the flavor.",
                    "A warm, humid spot works: an oven with only the light on, a heated shelf, or a covered bed in warm weather.",
                    "After curing, brush off soil gently and discard any that is cut, bruised, or soft.",
                ],
                storageTemp: "55–60 °F", humidity: "60–70%",
                shelfLife: "3–6 months cured and stored properly",
                yieldNote: "A 25 lb crop needs roughly 3 cubic feet of storage.",
                season: "Lift before frost, cure warm, store cool",
                notes: [
                    "Never refrigerate sweet potatoes — cold turns the center hard and creates a strange flavor.",
                    "Curing is not optional for flavor: uncured sweet potatoes are starchy and less sweet.",
                ]
            ),
            PreservationRecipe.freeze(
                "Sweet Potatoes", prep: "Wash, cook until almost tender, then peel and cube or mash.",
                blanchMinutes: nil,
                pack: "Pack cooked sweet potato into containers with a little cooking liquid, leaving headspace, or mash and freeze in portions.",
                shelfLife: "10–12 months at 0 °F",
                season: "After curing",
                effort: .moderate,
                notes: ["Raw frozen sweet potatoes discolor and stay hard — always cook first."]
            ),
            PreservationRecipe.dehydrate(
                "Sweet Potatoes", prep: "Cook, peel, and slice thin or mash and spread on trays.",
                tempF: 135, hours: "8–12 hours",
                done: "the slices are brittle or the mash is dry and flaky",
                blanchFirst: "Cook until almost tender before drying — raw sweet potato doesn't rehydrate well.",
                shelfLife: "6–12 months in airtight jars",
                season: "After curing",
                notes: ["Dried sweet potato reheated with a little water makes a good side or a pie filling."]
            ),
        ],

        "Celeriac": [
            PreservationRecipe.coldStore(
                "Celeriac", prep: "Cut off the stems and leave the root unwashed. A thin layer of soil protects it in storage.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "3–5 months",
                place: "damp sand or peat, or the fridge crisper",
                season: "Late fall into spring",
                extraSteps: ["Keep it from drying out — celeriac shrivels faster than most roots; a damp towel loop works in the fridge."],
                notes: ["Cut celeriac discolors fast; submerge cubes in water in the fridge if you've prepped ahead."]
            ),
            PreservationRecipe.freeze(
                "Celeriac", prep: "Peel the tough knobby skin, then cube or slice.",
                blanchMinutes: 3,
                pack: "Blanch 3 minutes, chill, drain, and bag.",
                shelfLife: "8–10 months at 0 °F",
                season: "Fall",
                notes: ["Frozen celeriac is for soups and purées — it won't stay crisp."]
            ),
        ],

        "Horseradish": [
            PreservationRecipe.coldStore(
                "Horseradish", prep: "Lift roots in late fall after frost and store in the fridge or a cold, dark place. They keep for months this way.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "3–6 months",
                place: "the fridge crisper in a perforated bag, or damp sand outdoors",
                season: "Late fall into spring",
                notes: ["Horseradish is at its hottest after a hard frost."]
            ),
            PreservationRecipe.pickle(
                "Horseradish", prep: "Scrub roots well and peel. Grate finely — the finer you grate, the more heat you release.",
                brine: "Mix 1 cup vinegar (5%) with 1/2 cup water per cup of grated horseradish, plus about 1 teaspoon salt. Add the vinegar to the grated root immediately — acid stops the enzymatic heat from fading.",
                processMinutes: nil,
                yieldNote: "A 4 lb root yields about 2 cups grated sauce.",
                season: "Late fall and winter",
                notes: [
                    "Grate in a well-ventilated area or with the fan on — the fumes make eyes water.",
                    "Refrigerator horseradish sauce keeps for months cold; for shelf-stable jars use a tested recipe and a water bath.",
                ]
            ),
        ],

        "Salsify": [
            PreservationRecipe.coldStore(
                "Salsify", prep: "Brush off soil and store unwashed, or wash and refrigerate for near-term use.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–4 months",
                place: "damp sand or peat, or the fridge crisper",
                season: "Late fall into spring",
                notes: ["Salsify oxidizes fast once cut — keep it in acidulated water if prepping ahead."]
            ),
            PreservationRecipe.freeze(
                "Salsify", prep: "Scrub well, cut into pieces, and drop into acidulated water to prevent blackening.",
                blanchMinutes: 3,
                pack: "Blanch 3 minutes, chill, drain, and bag.",
                shelfLife: "8–10 months at 0 °F",
                season: "Fall",
                notes: ["Salsify is often called 'oyster plant' for its flavor when cooked."]
            ),
        ],

        "Garlic": [
            PreservationRecipe.cure(
                "Garlic", prep: "Stop watering about a week before harvest and lift the whole bulb when the lower leaves are brown but 4–6 green leaves remain.",
                cureSteps: [
                    "Cure in a warm (70–90 °F), dry, shaded, airy spot for 2–4 weeks until the outer skins are papery and the necks are completely dry.",
                    "Braid or net the hardnecks, or lay them in a single layer with air around every bulb.",
                    "Trim stems to about 1 inch and cut the roots flush once cured. Don't remove too much stem — short stems dry poorly and don't store.",
                ],
                storageTemp: "55–65 °F for softnecks; 32–40 °F for long-term hardneck storage", humidity: "60–70%",
                shelfLife: "Softnecks 4–6 months; hardnecks 6–9 months cured and stored cool",
                yieldNote: "A 50-plant row yields roughly 2–3 quarts of bulbs.",
                season: "Lift midsummer, cure 2–4 weeks",
                notes: [
                    "Never cure garlic in direct sun — it cooks the outer skins and shortens storage life.",
                    "Discard any bulb that is soft, moldy, or has a dark sunken stain; one bad bulb spreads through a bin.",
                    "Don't store garlic near potatoes — they don't belong together.",
                ]
            ),
            PreservationRecipe.freeze(
                "Garlic", prep: "Peel individual cloves. You can freeze whole peeled cloves, chopped, or minced.",
                blanchMinutes: nil,
                pack: "Spread peeled cloves on a tray to freeze individually, then bag. Minced garlic freezes well with a little oil or water in an ice-cube tray.",
                shelfLife: "6–12 months at 0 °F",
                yieldNote: "A 1 lb bulb yields about 1 cup minced.",
                season: "After curing",
                extraSteps: ["Peel a week ahead and let cloves dry a day before freezing — wet cloves clump."]
            ),
            PreservationRecipe.dehydrate(
                "Garlic", prep: "Peel cloves and slice thin, or mash to a paste and spread thin on trays.",
                tempF: 135, hours: "8–16 hours",
                done: "the slices are brittle and snap, or the paste is dry and flaky",
                shelfLife: "6–12 months in an airtight jar",
                yieldNote: "About 1 lb fresh yields roughly 1/2 cup dried slices.",
                season: "After curing",
                notes: ["Dried garlic is potent — pulverize to powder and use sparingly.", "Never store garlic-in-oil at room temperature; refrigerate or freeze it."]
            ),
            PreservationRecipe.ferment(
                "Garlic", prep: "Peel cloves and pack into a jar. Add chili flakes or herbs if you like.",
                saltPercent: 2.0,
                saltNote: " Fermented garlic needs an acid head start — combine 2% salt by weight of the cloves with enough vinegar or lemon juice to cover, or use a 3% brine and ferment briefly.",
                brine: true, days: "5–7 days at 65–72 °F",
                finish: "Taste at day 5 and refrigerate. Fermented garlic is milder and less aggressive than raw.",
                season: "After curing",
                notes: ["Garlic ferments safely only when submerged in acid or brine — never store garlic in oil at room temperature."]
            ),
        ],

        "Onions": [
            PreservationRecipe.cure(
                "Onions", prep: "Stop watering when the tops fall over, and lift on a dry day. Cure right where they grew if the weather is dry.",
                cureSteps: [
                    "Cure in a warm, dry, shaded, airy spot for 2–4 weeks until the outer skins are papery and the necks are dry and leathery.",
                    "Trim tops to 1 inch and roots flush once cured.",
                    "Cull anything with soft necks, scale, or damage — those will not store.",
                ],
                storageTemp: "45–55 °F for storage onions (32–40 °F only for very long storage of hardy varieties)", humidity: "65–70%",
                shelfLife: "2–4 months for most; sweet onions only a few weeks",
                yieldNote: "A 25 lb crop needs about 3 cubic feet of storage.",
                season: "Lift midsummer, cure 2–4 weeks",
                notes: [
                    "Sweet onions don't store — eat, pickle, or freeze them.",
                    "Never store onions with potatoes; they speed each other's spoilage and pick up off-flavors.",
                    "A soft, weeping, or musty-smelling onion goes in the compost, not the pantry.",
                ]
            ),
            PreservationRecipe.freeze(
                "Onions", prep: "Peel and chop, slice, or cube. Raw pack needs no blanch — blanching makes them soft and watery.",
                blanchMinutes: nil,
                pack: "Spread chopped onions on a tray to freeze individually, then bag. Rings get 10–15 seconds in boiling water if you prefer a blanch.",
                shelfLife: "8–12 months at 0 °F",
                yieldNote: "About 3 cups chopped per pound.",
                season: "After curing",
                notes: ["Frozen onions go soft when cooked — they're for soups, stews, and casseroles, not for raw or caramelizing."]
            ),
            PreservationRecipe.dehydrate(
                "Onions", prep: "Peel and slice into rings or dice thin. No blanch needed for diced onions.",
                tempF: 125, hours: "6–12 hours",
                done: "the pieces are brittle and snap, with no leathery center",
                shelfLife: "1 year in airtight jars",
                yieldNote: "About 2 lb fresh yields 1 cup dried slices.",
                season: "After curing",
                notes: ["Onion powder is just dried onion milled fine — dry fully before grinding or it clumps."]
            ),
            PreservationRecipe.pickle(
                "Onions", prep: "Peel and slice into rings or leave small onions whole. Pack into clean jars.",
                brine: "Combine 1 cup vinegar (5%) with 1 cup water per jar, plus 1 teaspoon pickling salt and whatever pickling spice you like.",
                processMinutes: nil,
                yieldNote: "A quart jar holds about 2 lb of sliced onions.",
                season: "Midsummer",
                notes: ["Refrigerator pickled onions keep for months cold and are excellent on tacos and sandwiches.", "For shelf-stable jars, use a tested canning recipe with a full water-bath process."]
            ),
            PreservationRecipe.ferment(
                "Onions", prep: "Slice and pack into a jar with a little salt and whatever else you like.",
                saltPercent: 2.0,
                saltNote: " Cover with 2–3% brine, or dry-salt the slices and let them release liquid for 30 minutes.",
                brine: true, days: "5–7 days at 65–72 °F",
                finish: "Taste at day 5 and refrigerate.",
                season: "Midsummer",
                notes: ["Fermented onions are milder and probiotic-rich — good in slaws and sandwiches."]
            ),
        ],

        "Shallots": [
            PreservationRecipe.cure(
                "Shallots", prep: "Lift when the tops die back and cure in a warm, dry, shaded, airy spot.",
                cureSteps: [
                    "Cure 2–3 weeks until the outer skins are papery and the necks are dry.",
                    "Braze or net the clusters and trim tops to 1 inch and roots flush.",
                ],
                storageTemp: "55–65 °F", humidity: "60–70%",
                shelfLife: "2–4 months",
                season: "Lift late summer, cure 2–3 weeks",
                notes: ["Shallots store shorter than standard onions — plan to use them through winter.", "Keep them away from potatoes."]
            ),
            PreservationRecipe.freeze(
                "Shallots", prep: "Peel and chop or leave whole if small.",
                blanchMinutes: nil,
                pack: "Flash-freeze on a tray, then bag.",
                shelfLife: "6–10 months at 0 °F",
                season: "After curing",
                notes: ["Frozen shallots are best cooked — they lose their raw bite."]
            ),
            PreservationRecipe.pickle(
                "Shallots", prep: "Peel whole or halve small shallots and pack into jars.",
                brine: "Combine 1 cup vinegar (5%) with 1 cup water per jar, plus 1 teaspoon pickling salt.",
                processMinutes: nil,
                season: "Midsummer",
                notes: ["Pickled shallots are excellent on cheese boards and keep for months refrigerated."]
            ),
        ],

        "Leeks": [
            PreservationRecipe.coldStore(
                "Leeks", prep: "Leave the root intact and don't wash until use — washing packed soil into the layers ruins storage.",
                temperature: "32–40 °F", humidity: "90–95%",
                shelfLife: "2–4 months",
                place: "the fridge crisper in a perforated bag, or a trench outdoors in mild climates",
                season: "Late fall into spring",
                notes: ["Leeks overwinter in the ground in mild climates and hold all winter."]
            ),
            PreservationRecipe.freeze(
                "Leeks", prep: "Slice crosswise and wash well — grit hides between the layers.",
                blanchMinutes: nil,
                pack: "Raw pack into bags; leeks don't need blanching and lose texture if you do.",
                shelfLife: "8–12 months at 0 °F",
                season: "Fall",
                notes: ["Frozen leeks go straight into soups and sautés."]
            ),
        ],
    ]
}
